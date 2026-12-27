extends RefCounted

# 阅读标记只存本机，按账号隔离。附件领取资格只认服务器。
const Rules = preload("res://scripts/cloud_rules.gd")
const Store = preload("res://scripts/account_store.gd")
const Tx = preload("res://scripts/wallet_transaction.gd")
const Claims = preload("res://scripts/cloud_claims.gd")
signal changed
var items := []
var seen := {}
var file := ""
var hint := ""
var loading := false
var next_poll := 0
var popup := true
var revision := 0
var unavailable := false

func reset(c) -> void:
	revision += 1
	items.clear()
	loading = false
	unavailable = false
	popup = true
	next_poll = 0
	hint = ""
	var uid := str(c.state.get("uid",""))
	var owner := "uid/" + uid if uid != "" else "slot/" + str(c.state.user)
	file = c.path + ".read-" + owner.sha256_text().left(24)
	seen = Store.first_valid(file,func(d): return d.get("seen") is Dictionary).get("data",{}).get("seen",{})
	changed.emit()

func announcements(c) -> Array:
	var source: Variant = c.config.get("announcements",[])
	var out := []
	if not source is Array:
		return out
	var now := Time.get_unix_time_from_system()
	for row in source:
		if not row is Dictionary:
			continue
		var title := str(row.get("title","")).strip_edges()
		var content := str(row.get("content",row.get("description",""))).strip_edges()
		if title == "" and content == "":
			continue
		if row.has("start") and not (Rules.timestamp(str(row.start)) >= 0 and Rules.timestamp(str(row.start)) <= now):
			continue
		if row.has("end") and not (now < Rules.timestamp(str(row.end))):
			continue
		out.append({"id":JSON.stringify([row.get("id",""),title,content]).sha256_text(),"title":title if title != "" else "会所公告","content":content,"end":row.get("end","")})
	return out

func letters() -> Array:
	var now := Time.get_unix_time_from_system()
	return items.filter(func(r): return Rules.timestamp(r.start) <= now and now < Rules.timestamp(r.end))

func mark(tab: String,id: String) -> void:
	var key := tab + "/" + id
	if seen.has(key):
		return
	seen[key] = true
	if file != "":
		Store.write(file,{"seen":seen})
	changed.emit()

func count(c) -> int:
	return mail_count()+news_count(c)

func mail_count() -> int:
	var total := 0
	for row in letters():
		if not seen.has("mail/"+row.id) or (not row.claimed and row.coins > 0):
			total += 1
	return total

func news_count(c) -> int:
	var total := 0
	for row in announcements(c):
		if not seen.has("news/"+row.id):
			total += 1
	return total

func refresh(c) -> void:
	if loading or c.state.token == "" or not c.verified or c.claiming or c.busy:
		return
	loading = true
	var request_id := revision
	var generation: int = c.epoch
	var result: Dictionary = await c._request("mail",HTTPClient.METHOD_GET,{},true)
	if request_id != revision:
		return
	loading = false
	if Claims.stale(c,generation) or c.state.token == "":
		return
	next_poll = Time.get_ticks_msec()+60000
	if result.code in [401,403]:
		if c.busy or c.claiming:
			next_poll = 0
			return
		c._retry(result.code)
		return
	if result.code == 429:
		hint = result.body.detail
		next_poll = Time.get_ticks_msec()+int(result.body.retry_after)*1000
		changed.emit()
		return
	unavailable = result.code == 404
	if c._ok(result) and result.body.get("items") is Array:
		var fresh := []
		for row in result.body.items:
			if not row is Dictionary or not row.get("id") is String or row.id == "" or not row.get("claimed") is bool or not Rules.integer(row.get("coins")):
				continue
			if not row.get("start") is String or not row.get("end") is String or not is_finite(Rules.timestamp(row.start)) or not row.get("title") is String or not row.get("content") is String:
				continue
			if not Rules.integer(row.get("uid",0)):
				continue
			if int(row.get("uid",0)) != 0 and str(c.state.get("uid","")) != "" and str(int(row.uid)) != str(c.state.uid):
				continue
			fresh.append(row)
		items = fresh
		hint = ""
	else:
		hint = "邮件服务暂未开放" if unavailable else "邮箱连接失败，稍后自动重试"
		next_poll = Time.get_ticks_msec() + (180000 if unavailable else 20000)
	changed.emit()

func take(c,tab: String,id: String) -> String:
	if c.state.token == "":
		return "请先登录"
	if c.claiming or c.busy or c.signing_out:
		return "正在同步，请稍候"
	if not c.verified or c.app.closing:
		c.manual_sync()
		return "正在核对存档，请稍后再试"
	if tab == "code" and not RegEx.create_from_string("^[A-Za-z0-9_.-]{8,64}$").search(id):
		return "请输入 8 至 64 位在线兑换码"
	if tab == "mail" and not letters().any(func(r): return r.id == id and not r.claimed):
		return "邮件已领取或已过期"
	var generation: int = c.epoch
	# 跨 HTTP 等待冻结原钱包。账号重载时只释放本次请求持有的锁。
	var owner: Node = c.wallet
	if owner.has_meta(&"cloud_reward_lock") or owner.get_meta(&"wallet_committing",false) or owner.save_blocked:
		return "钱包忙，请稍后重试"
	var ticket := RefCounted.new()
	owner.set_meta(&"cloud_reward_lock",ticket)
	c.claiming = true
	revision += 1
	loading = false
	var result := await _settle(c,tab,id,generation)
	if is_instance_valid(owner) and owner.has_meta(&"cloud_reward_lock") and owner.get_meta(&"cloud_reward_lock") == ticket:
		owner.remove_meta(&"cloud_reward_lock")
	if generation == c.epoch:
		c.claiming = false
		next_poll = 0
		changed.emit()
	return result

func _settle(c,tab: String,id: String,generation: int) -> String:
	# 清空防抖窗口，再发起带版本的服务端事务。首次 409 只允许同步后重试一次。
	var route := "mail/claim" if tab == "mail" else "redeem"
	for attempt in 2:
		if attempt or c.due >= 0 or c.conflict or Rules.digest(c.snapshot) != c.state.hash:
			await c._sync()
		if Claims.stale(c,generation) or c.due >= 0 or not c.verified or c.state.token == "" or c.busy:
			return "请回到大厅完成云档同步"
		var rev := int(c.state.version)
		var body := {"id":id,"version":rev}
		var reply: Dictionary = await c._request(route,HTTPClient.METHOD_POST,body,true)
		if Claims.stale(c,generation):
			return "账号已变更"
		if reply.code == 0:
			# 丢失响应，重放同一幂等请求，不在本机加钱。
			reply = await c._request(route,HTTPClient.METHOD_POST,body,true)
			if Claims.stale(c,generation):
				return "账号已变更"
		match reply.code:
			429:
				return reply.body.detail
			401,403:
				c._retry(reply.code)
				return c.status
			404:
				return "邮件已撤回或过期" if tab == "mail" else ("在线兑换暂未开放" if unavailable or reply.body.get("detail") == "Not Found" else "兑换码无效、已过期或不适用于此账号")
			409:
				if reply.body.get("detail") == "已领完":
					return "兑换名额已用完"
				if attempt == 0 and Rules.integer(reply.body.get("version")):
					continue
				c._retry(409)
				return "存档有变化，请稍后重试"
			422:
				return "请检查兑换信息或账号余额"
		var receipt: Dictionary = reply.body
		var valid: bool = c._ok(reply) and receipt.get("ok") == true and receipt.get("already_claimed") is bool and Rules.integer(receipt.get("balance")) and Rules.integer(receipt.get("version"))
		var read: Dictionary = await c.get_save()
		if Claims.stale(c,generation):
			return "账号已变更"
		if read.code in [401,403]:
			c._retry(read.code)
			return c.status
		var remote: Variant = read.body.get("data")
		if valid and read.code == 200 and remote is Dictionary and read.body.get("version") == receipt.version and int(receipt.version) >= rev and remote.get("balance") == receipt.balance and c.due < 0:
			var expected: Dictionary = c.snapshot.duplicate(true)
			expected.balance = int(receipt.balance)
			# 其他设备还改动过物品或牌局时，交给整档恢复，避免局部覆盖。
			if Rules.digest(expected) == Rules.digest(remote):
				# 至此已完成整档回读。以下直至提交没有 await。
				c.wallet.remove_meta(&"cloud_reward_lock")
				var amount := int(receipt.balance)-int(c.wallet.balance)
				if amount != 0 and not Tx.commit(c.wallet,{"balance":int(receipt.balance)}):
					c.verified = false
					c._retry(0)
					return "本机保存失败，将重新核对云档"
				# 写盘时身份或教程也可能推进，只确认服务端实际保存的快照。
				c.due = -1 if Rules.digest(c.snapshot) == Rules.digest(remote) else Time.get_ticks_msec()+3000
				c._ack(int(receipt.version),remote)
				if tab == "mail":
					for row in items:
						if row.id == id:
							row.claimed = true
				if receipt.already_claimed:
					return "已领取，余额已核对"
				if amount > 0:
					c.wallet.currency_rewarded.emit("chips",amount)
				return "已确认收信" if amount == 0 else "领取成功 · 当前 %s 筹码" % preload("res://scripts/amount_format.gd").number(int(receipt.balance))
		c.verified = false
		c._retry(0)
		c.due = Time.get_ticks_msec()
		return "正在核对云档，请回大厅查看结果"
	return "请稍后重试"
