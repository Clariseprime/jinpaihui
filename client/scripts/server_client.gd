extends Node

const Rules = preload("res://scripts/cloud_rules.gd")
const Store = preload("res://scripts/account_store.gd")
const Tx = preload("res://scripts/wallet_transaction.gd")
const CloudPanel = preload("res://scripts/cloud_panel.gd")
const Accounts = preload("res://scripts/cloud_accounts.gd")
const Claims = preload("res://scripts/cloud_claims.gd")
# 部署 HTTPS 后直接配置最终地址，不跟随重定向或绕过证书验证。
var base_url := OS.get_environment("JPH_API_BASE").strip_edges().trim_suffix("/")
var default_url := str(ProjectSettings.get_setting("club/server/base_url","http://127.0.0.1:18080")).trim_suffix("/")
func _init() -> void:
	if base_url.is_empty(): base_url = default_url

var routed := false
var cloud_only := false
var bootstrap := true
var draining := false
var meter

func require_cloud() -> void:
	cloud_only = true
	server_required = true
	process_mode = Node.PROCESS_MODE_ALWAYS

func flush_cloud() -> bool:
	if not cloud_only or bootstrap:
		return true
	if claiming or busy or state.token == "":
		return false
	if due >= 0 or Rules.digest(snapshot) != state.hash:
		await _sync()
	return verified and not busy and due < 0 and Rules.digest(snapshot) == state.hash
var claiming := false
var signing_out := false
var server_required := false
var waiting_for_lobby := false
var show_login := false
var path := "user://server_session.json"
var state := {"user":"", "token":"", "version":-1, "hash":""}
var config := {}
var update := {}
var status := "本地游戏"
var wallet
var app
var panel
var snapshot := {}
var epoch := 0
var busy := false
var verified := false
var due := 0
var delay := 3
var refresh_at := 0
var checking := false
var version_checked := false
var started := false
var conflict := false
var auth_attempt := 0
var inbox := preload("res://scripts/cloud_inbox.gd").new()
var next_notice := 0
var cooldowns := {}

func wait_seconds(endpoint: String, method: int) -> int:
	var key := "%s:%d" % [endpoint,method]
	return maxi(0,ceili((int(cooldowns.get(key,0))-Time.get_ticks_msec())/1000.0))

func _limited(endpoint: String,method: int) -> Dictionary:
	var seconds := wait_seconds(endpoint,method)
	return {"code":429,"body":{"code":"rate_limited","retry_after":seconds,"detail":"操作频繁，请在 %d 秒后重试" % seconds}}

func _cooldown(endpoint: String,method: int,body: Dictionary,headers: PackedStringArray) -> void:
	var raw: Variant = body.get("retry_after",0)
	var seconds := int(raw) if Rules.integer(raw) else 0
	for h in headers:
		if h.get_slice(":",0).to_lower() == "retry-after":
			var value := h.substr(h.find(":")+1).strip_edges()
			if value.is_valid_int():
				seconds = maxi(seconds,value.to_int())
	var key := "%s:%d" % [endpoint,method]
	cooldowns[key] = Time.get_ticks_msec()+1000*(seconds if seconds > 0 else 30)

func cancel_login() -> void:
	auth_attempt += 1

# 正式场景在读档前选择文件，测试必须显式提供隔离目录。
func prepare_account(account) -> void:
	if not routed:
		if path == "user://server_session.json":
			# 不同自建服务使用不同凭证，避免切换后发送旧令牌。
			path = "user://server_session_" + (base_url+"|"+ProjectSettings.globalize_path(account.storage_path)).sha256_text().left(24) + ".json"
		state = Accounts.load_index(path)
		routed = true
		show_login = state.token == ""
	Accounts.route(account,state)
	if cloud_only:
		account.storage_path = "cloud://live"
		account.manual_storage_path = "cloud://disabled"

func can_switch() -> bool:
	if cloud_only and state.token == "" and not busy and not claiming:
		return true
	return not busy and not claiming and is_instance_valid(app) and not app.closing and (not routed or app.account_safe())

# 仅撤销当前会话。服务不可达时保留登录状态，允许用户明确选择仅本机退出。
func logout(switching := false, local_only := false) -> String:
	if not can_switch():
		return "请回到大厅并等待同步完成"
	if cloud_only and not await flush_cloud():
		return "云端尚未确认进度，请等待同步后再退出"
	if state.token != "" and not local_only:
		var generation := epoch
		signing_out = true
		busy = true
		var reply := await _request("logout",HTTPClient.METHOD_POST,{},true)
		signing_out = false
		if generation != epoch:
			return "当前账号已变更"
		busy = false
		if not _ok(reply) and reply.code != 401:
			return "未能确认服务端退出，请重试或仅在本机退出"
		state.token = ""
		verified = false
	return change_account("","",switching)

func change_account(user: String, token: String, prompt := false, uid := "", entered := "") -> String:
	if not can_switch():
		return "请结束牌局并回到大厅，等待同步完成"
	if cloud_only and not bootstrap and state.token == "" and user != "" and state.user != user:
		return "请先重新登录原账号，完成云端同步"
	var previous := state
	var target := Accounts.select(state,user,token,uid,entered)
	if not Accounts.persist_switch(path,target):
		return "无法保存登录凭证"
	state = target
	if routed and previous.user != user:
		if not app.reload_account():
			state = previous
			Accounts.persist_switch(path,previous)
			return "切换失败，已保留原存档"
	if cloud_only and previous.user != user:
		Store.live.clear()
		bootstrap = true
		prompt = token == ""
	epoch += 1
	inbox.reset(self)
	auth_attempt += 1
	verified = false
	conflict = false
	delay = 3
	due = Time.get_ticks_msec() if token != "" else -1
	status = "正在核对云存档" if token != "" else "本地游戏"
	show_login = prompt
	if prompt and previous.user == user:
		show_login = false
		panel.login()
	return ""

func manual_sync() -> void:
	if state.token != "" and not busy and not claiming:
		due = Time.get_ticks_msec()
		_schedule()

func last_sync() -> String:
	var stamp := int(state.get("synced",0))
	if stamp == 0:
		return "尚未同步"
	return Time.get_datetime_string_from_unix_time(stamp + int(Time.get_time_zone_from_system().bias)*60,true)

# 不在自动加载时自行读档。只由正常游戏入口绑定，评审及无窗口测试默认不联网。
func attach(host, account) -> void:
	epoch += 1
	app = host
	wallet = account
	waiting_for_lobby = false
	busy = false
	claiming = false
	verified = false
	if not started:
		if not routed:
			state = Accounts.load_index(path)
			show_login = state.token == ""
		panel = CloudPanel.new()
		panel.client = self
		add_child(panel)
		started = true
	inbox.reset(self)
	if cloud_only:
		if not is_instance_valid(meter):
			meter = preload("res://scripts/network_meter.gd").new()
			add_child(meter)
		status = "正在读取云端进度…"
		meter.refresh()
		show_login = state.token == ""
	if show_login:
		show_login = false
		panel.login()
	snapshot = Store.first_valid(wallet.storage_path, wallet._valid_manual_snapshot).get("data", wallet.snapshot())
	wallet.live_saved.connect(_saved)
	due = Time.get_ticks_msec()
	_schedule()

func add_entry(overlay) -> void:
	if started:
		overlay.small_button("限时活动 · 云存档", Rect2(.008,.887,.161,.069), panel.events)
		refresh_at = 0

func _process(_delta: float) -> void:
	if started and is_instance_valid(wallet) and wallet.is_inside_tree() and not app.closing:
		_schedule()

func _notify_lobby() -> void:
	if cloud_only and state.token == "" and panel.mode == "":
		panel.login()
		return
	if panel.mode != "" or not app.has_method("account_safe"):
		return
	if show_login and app.account_safe():
		show_login = false
		panel.login()
		return
	if not inbox.popup or not verified or busy or claiming or not app.cloud_safe():
		return
	if is_instance_valid(app.welcome_overlay) or (is_instance_valid(app.player_guide) and app.player_guide.mode != "") or app.current.has_node("IdentityCenter"):
		return
	for row in inbox.announcements(self):
		if not inbox.seen.has("news/"+row.id):
			inbox.popup = false
			panel.center("news",row.id)
			return

func _schedule() -> void:
	var now := Time.get_ticks_msec()
	if now >= inbox.next_poll and not inbox.loading and verified and not busy and not claiming:
		inbox.refresh(self)
	if now >= next_notice:
		next_notice = now + 1000
		_notify_lobby()
	if not checking and now >= refresh_at:
		_public()
	if waiting_for_lobby:
		if not app.cloud_safe():
			return
		waiting_for_lobby = false
	if not busy and not claiming and state.token != "" and due >= 0 and now >= due:
		_sync()

# 每个请求独占节点，不跟随跳转，防止把授权头带到别的主机。
func _request(endpoint: String, method: int, body := {}, auth := false) -> Dictionary:
	# 生产只使用系统信任的 HTTPS 证书。仅允许本机回环模拟服务明文联调。
	var loopback := base_url.begins_with("http://127.0.0.1:") and base_url.trim_prefix("http://127.0.0.1:").is_valid_int()
	if not base_url.begins_with("https://") and not loopback:
		return {"code":0,"body":{}}
	if wait_seconds(endpoint,method) > 0:
		return _limited(endpoint,method)
	var payload := "" if method == HTTPClient.METHOD_GET else JSON.stringify(body,"",true,true)
	if payload.to_utf8_buffer().size() > 5 * 1024 * 1024:
		return {"code":413,"body":{}}
	var http := HTTPRequest.new()
	http.timeout = 8
	http.max_redirects = 0
	http.body_size_limit = 8388608
	add_child(http)
	var headers := PackedStringArray(["Accept: application/json","Content-Type: application/json"])
	if auth:
		headers.append("Authorization: Bearer " + state.token)
	var began := Time.get_ticks_msec()
	var err := http.request(base_url + "/api/" + endpoint, headers, method, payload)
	var result := {"code":0,"body":{}}
	if err == OK:
		var r: Array = await http.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			result.code = r[1]
			var parser := JSON.new()
			if endpoint == "logout" and r[3].is_empty():
				result.body = {}
			elif parser.parse(r[3].get_string_from_utf8()) == OK and parser.data is Dictionary:
				result.body = parser.data
			elif result.code >= 200 and result.code < 300:
				result.code = 0
			if result.code == 429:
				_cooldown(endpoint,method,result.body,r[2])
				result = _limited(endpoint,method)
	http.queue_free()
	if is_instance_valid(meter):
		meter.sample(result.code,Time.get_ticks_msec()-began)
	return result

func register(username: String, password: String) -> Dictionary:
	return await _request("register", HTTPClient.METHOD_POST, {"username":username,"password":password})

func login(username: String, password: String) -> Dictionary:
	return await _request("login", HTTPClient.METHOD_POST, {"username":username,"password":password})

func get_save() -> Dictionary:
	return await _request("save", HTTPClient.METHOD_GET, {}, true)

func put_save(data: Dictionary, version: int) -> Dictionary:
	# Godot 解析 JSON 后数字可能变为 float。后端领奖严格检查整数筹码，
	# 只恢复无损的整数类型，不截断小数，不改变原快照。
	if not Rules.integer(data.get("balance")):
		return {"code":422,"body":{"code":"invalid_balance"}}
	var payload := data.duplicate()
	payload.balance = int(data.balance)
	return await _request("save", HTTPClient.METHOD_PUT, {"data":payload,"version":version}, true)

func get_config() -> Dictionary:
	return await _request("config", HTTPClient.METHOD_GET)

func get_version() -> Dictionary:
	return await _request("version", HTTPClient.METHOD_GET)

func _ok(r: Dictionary) -> bool:
	return r.code >= 200 and r.code < 300

func _public() -> void:
	checking = true
	var c := await get_config()
	var valid := _ok(c) and c.body.get("activities") is Array
	if valid:
		config = c.body
		var caps: Variant = config.get("capabilities",{})
		if caps is Dictionary and caps.get("server_claim") == true:
			server_required = true
		panel.refresh_events()
		inbox.changed.emit()
	if not version_checked:
		var v := await get_version()
		if _ok(v) and v.body.get("latest_version") is String:
			version_checked = true
			var url := str(v.body.get("download_url",""))
			if Rules.newer(v.body.latest_version, ProjectSettings.get_setting("application/config/version")) and url.begins_with("https://") and url == url.strip_escapes():
				update = v.body
				panel.offer()
	refresh_at = Time.get_ticks_msec() + (300000 if valid and version_checked else 15000)
	checking = false

func authenticate(user: String, password: String, create: bool) -> String:
	if busy or state.token != "":
		return "正在同步或已登录"
	if user.is_empty() or password.length() < 6:
		return "请输入用户名和至少 6 位密码"
	if not can_switch():
		return "请先回到大厅再登录"
	var generation := epoch
	busy = true
	var attempt := auth_attempt
	var result: Dictionary
	if create:
		result = await register(user,password)
	else:
		result = await login(user,password)
	if generation != epoch:
		return "当前账号已变更"
	busy = false
	if attempt != auth_attempt:
		return "已取消"
	if result.code == 429:
		return result.body.detail
	if result.code == 403:
		return "账号已停用，请联系管理员或切换账号"
	if create and result.code == 409:
		return "用户名已被注册"
	var token: Variant = result.body.get("token")
	if not _ok(result) or not token is String or token == "" or token != token.strip_escapes():
		return "连接失败，请检查网络后重试" if result.code == 0 else "登录或注册失败，请检查账号密码"
	var canonical: Variant = result.body.get("username",user)
	var uid: Variant = result.body.get("user_id","")
	if not canonical is String or canonical.strip_edges().is_empty() or not (uid is String or Rules.integer(uid)):
		return "登录响应中的账号信息无效"
	var identity := str(uid) if uid is String else str(int(uid))
	return change_account(canonical.strip_edges(),token,false,identity,user)

func _saved(data: Dictionary) -> void:
	snapshot = data.duplicate(true)
	due = Time.get_ticks_msec() + (400 if cloud_only else 3000)
	if state.token != "":
		status = "等待上传"
	elif state.user == "":
		status = "本地游戏"

func _retry(code: int) -> void:
	busy = false
	if cloud_only and code != 409:
		verified = false
	if code == 429:
		var seconds := maxi(wait_seconds("save",HTTPClient.METHOD_GET),wait_seconds("save",HTTPClient.METHOD_PUT))
		due = Time.get_ticks_msec()+maxi(seconds,3)*1000
		status = "同步请求频繁，稍后自动重试"
		return
	if code == 413:
		due = -1
		status = "存档超过 5 MB，无法上传，请勿关闭游戏"
		return
	if code in [401,403]:
		state.token = ""
		due = -1
		inbox.reset(self)
		verified = false
		Accounts.persist_switch(path,state)
		status = "账号已停用，请联系管理员" if code == 403 else "登录已失效，请重新登录"
		if app.has_method("account_safe") and not app.account_safe():
			show_login = true
		else:
			panel.login()
		return
	status = "存档版本冲突，正在重新同步" if code == 409 else "云存档暂不可用，稍后自动重试"
	due = maxi(due, Time.get_ticks_msec() + delay * 1000)
	delay = mini(delay * 2, 60)

func _ack(version: int, data: Dictionary) -> void:
	state.synced = int(Time.get_unix_time_from_system())
	state.version = version
	state.hash = Rules.digest(data)
	conflict = false
	verified = true
	bootstrap = false
	delay = 3
	busy = false
	status = "已同步 · v%d" % version if due < 0 else "等待上传"
	if not Store.write(path,state):
		_retry(0)

# 每轮先读再写。未确认快照与上次确认摘要不同，断电或断网后仍能发现。
func _sync() -> void:
	busy = true
	status = "正在同步云存档…"
	due = -1
	var generation := epoch
	var r := await get_save()
	if generation != epoch:
		return
	if not _ok(r) or not Rules.integer(r.body.get("version")) or not r.body.has("data"):
		_retry(r.code)
		return
	if due >= 0 or not is_instance_valid(wallet) or app.closing:
		busy = false
		return
	var remote: Variant = r.body.data
	var rev := int(r.body.version)
	if remote == null:
		remote = {}
	if not remote is Dictionary or (not remote.is_empty() and (not Rules.integer(remote.get("balance")) or not wallet._valid_manual_snapshot(remote))):
		_retry(0)
		status = "云档格式不兼容，已保留本地档"
		return
	# 每次冷启动以服务器为准。历史会话摘要相同也必须加载整档。
	if cloud_only and bootstrap and not remote.is_empty():
		if not app.install_cloud(remote):
			_retry(0)
			return
		_ack(rev,remote)
		return
	if cloud_only and remote.is_empty() and int(state.version)>0:
		_retry(0)
		status = "云端缺少原有进度，已暂停以保护存档"
		return
	var local := snapshot.duplicate(true)
	var dirty: bool = state.hash != "" and Rules.digest(local) != state.hash
	var ahead := rev > int(state.version)
	var upload: bool = remote.is_empty() or dirty or conflict or rev < int(state.version)
	var candidate := local
	if not remote.is_empty() and (ahead or conflict):
		if dirty or conflict:
			candidate = Rules.merge(local,remote)
		else:
			candidate = remote
			upload = false
	if Rules.digest(candidate) != Rules.digest(local):
		if not app.cloud_safe():
			busy = false
			verified = false
			waiting_for_lobby = true
			status = "回到大厅后同步"
			due = Time.get_ticks_msec() + 1500
			return
		if not app.install_cloud(candidate):
			_retry(0)
			return
		# 切场景后再上传合并结果，避免旧牌局覆盖新档。
		if not upload:
			_ack(rev,candidate)
		return
	if not upload or Rules.digest(remote) == Rules.digest(local):
		_ack(rev,local)
		return
	var put := await put_save(local,rev)
	if generation != epoch:
		return
	if put.code == 409:
		conflict = true
		_retry(409)
	elif _ok(put) and Rules.integer(put.body.get("version")) and int(put.body.version) > rev:
		_ack(int(put.body.version),local)
	else:
		_retry(put.code)

func events() -> Array:
	return Rules.active(config.get("activities",[]), Time.get_unix_time_from_system())

func redeem(id: String) -> String:
	if claiming or busy:
		return "正在同步，请稍候"
	if state.token == "":
		return "请先登录再领取"
	if id in wallet.claimed:
		return "已领取"
	if not verified or conflict or app.closing:
		return "请先完成云档同步"
	var generation := epoch
	claiming = true
	var result: String = await Claims.redeem(self,id,generation)
	if generation == epoch:
		claiming = false
	return result

func claim(id: String) -> String:
	if server_required:
		return "该活动由服务器发奖"
	if state.token == "":
		return "请先登录再领取"
	if not verified or conflict or busy or app.closing:
		return "请先等待云档同步完成"
	if id in wallet.claimed:
		return "已领取"
	for row in events():
		if str(row.id) == id:
			var amount := Rules.reward(row)
			var ids: Array = wallet.claimed.duplicate()
			ids.append(id)
			if amount <= 0 or not Tx.commit(wallet,{"balance":wallet.balance + amount,"claimed":ids}):
				return "奖励无效或写盘失败，未发放"
			wallet.currency_rewarded.emit("chips",amount)
			return "获得 %d 筹码" % amount
	return "活动未开始或已结束"
