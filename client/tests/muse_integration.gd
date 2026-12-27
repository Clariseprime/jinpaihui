extends SceneTree

# 使用真实隔离服务，必须由专用临时引擎启动，测试入口不接受生产地址。
var c
var phase: String
var pw: String
var user := "Jo\u0301int玩家"

func _initialize() -> void:
	var dir := OS.get_executable_path().get_base_dir()
	if not dir.get_file().begins_with("jph-muse-") or not OS.get_user_data_dir().begins_with(dir) or DisplayServer.get_name() != "headless":
		quit(2)
		return
	run.call_deferred()

func bind(n: Node) -> void:
	if n.name == "BlackjackSession" and n.has_method("prepare_storage"):
		n.prepare_storage()
		c.prepare_account(n)

func loaded() -> void:
	c.attach(current_scene,current_scene.session)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	phase = args[0]
	pw = OS.get_environment("JPH_TEST_SECRET")
	c = root.get_node("ServerClient")
	c.base_url = "http://127.0.0.1:" + str(int(args[1]))
	create_timer(24).timeout.connect(func(): print("TIMEOUT ",phase," ",c.status); quit(3))
	node_added.connect(bind)
	scene_changed.connect(loaded)
	assert(change_scene_to_file("res://scenes/casino_app.tscn") == OK)
	await scene_changed
	if phase == "old":
		c.panel.close()
		assert(await c.authenticate(user,pw,true) == "")
		await scene_changed
	while not c.verified or c.checking:
		await process_frame
	print(phase," uid=",c.state.uid," balance=",c.wallet.balance," v=",c.state.version," claim=",c.server_required)
	assert(c.state.user == "Jóint玩家" and c.state.uid != "")
	if phase == "old":
		assert(not c.server_required and c.wallet.balance == 12000)
		print(await c.redeem("welcome_2026"))
		while c.busy or c.due >= 0:
			await process_frame
		assert(c.wallet.balance == 22000)
	elif phase == "enable":
		assert(c.server_required and c.wallet.balance == 22000)
		var legacy: Dictionary = await c._request("claim",HTTPClient.METHOD_POST,{"activity_id":"welcome_2026","version":int(c.state.version)},true)
		print("legacy ",legacy.code," ",legacy.body.get("legacy")," balance ",legacy.body.get("balance"))
		assert(legacy.body.get("legacy") == true and legacy.body.balance == 22000)
		print("bad config ",await c.redeem("test_bad"))
		assert(c.wallet.balance == 22000)
		# 另一个设备先回写刚读到的完整存档，校验真实的版本冲突及数值类型。
		var before: Dictionary = await c.get_save()
		var pushed: Dictionary
		if OS.get_environment("JPH_OLD_FLOAT") == "1":
			pushed = await c._request("save",HTTPClient.METHOD_PUT,{"data":before.body.data,"version":int(before.body.version)},true)
		else:
			pushed = await c.put_save(before.body.data,int(before.body.version))
		assert(pushed.code == 200)
		var stale: Dictionary = await c._request("claim",HTTPClient.METHOD_POST,{"activity_id":"test_active","version":int(before.body.version)},true)
		print("stale claim ",stale.code," ",stale.body.get("code"))
		assert(stale.code == 409)
		print("award ",await c.redeem("test_active"))
		assert(c.wallet.balance == 27000)
		assert(c.state.version == (5 if OS.get_environment("JPH_OLD_FLOAT") == "1" else 4))
		assert(await c.redeem("test_active") == "已领取")
		var other := preload("res://scripts/server_client.gd").new()
		root.add_child(other)
		other.base_url = c.base_url
		other.state.token = (await other.login(user,pw)).body.token
		var dup: Dictionary = await other._request("claim",HTTPClient.METHOD_POST,{"activity_id":"test_active","version":1},true)
		assert(dup.body.already_claimed and dup.body.balance == 27000)
		print("duplicate other session PASS")
		other.queue_free()
	else:
		assert(c.wallet.balance == 27000 and c.wallet.claimed.size() == 2)
		var read: Dictionary = await c.get_save()
		assert(read.body.data.balance == 27000 and read.body.data.has("player_profile"))
		var old: String = c.state.token
		assert(await c.logout() == "")
		await scene_changed
		assert(c.wallet.balance == 12000 and c.wallet.claimed.is_empty())
		var check := preload("res://scripts/server_client.gd").new()
		root.add_child(check)
		check.base_url = c.base_url
		check.state.token = old
		assert((await check.get_save()).code == 401)
		print("logout revoked + guest isolated PASS")
		check.queue_free()
	print("PASS ",phase)
	quit()
