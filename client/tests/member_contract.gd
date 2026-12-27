extends SceneTree

var c
var root_path: String

func _initialize() -> void:
	root_path = OS.get_environment("APPDATA").replace("\\","/")
	if not root_path.get_file().begins_with("jph-member-") or DisplayServer.get_name() != "headless" or not OS.get_user_data_dir().begins_with(root_path):
		quit(2)
		return
	run.call_deferred()

func bind(node: Node) -> void:
	if node.name == "BlackjackSession" and node.has_method("prepare_storage"):
		node.prepare_storage()
		c.prepare_account(node)

func loaded() -> void:
	c.attach(current_scene,current_scene.session)

func ready_account(name: String) -> void:
	assert(await c.authenticate(name,"sample-pass",false) == "")
	await scene_changed
	while not c.verified or c.checking:
		await process_frame
	assert(c.state.user == name and c.wallet.storage_path != c.wallet.manual_storage_path)

func run() -> void:
	c = root.get_node("ServerClient")
	# 旧版已绑定账号继续使用原档，退出时主索引及备份均不保留令牌。
	var old_path := root_path.path_join("legacy.json")
	assert(c.Store.write(old_path,{"user":"legacy","token":"synthetic","hash":"base","version":7}))
	var index: Dictionary = c.Accounts.load_index(old_path)
	assert(index.original == "legacy")
	var local: Dictionary = c.Accounts.select(index,"","")
	assert(c.Accounts.persist_switch(old_path,local))
	for suffix in ["",".bak"]:
		assert(JSON.parse_string(FileAccess.get_file_as_string(old_path+suffix)).token == "")
	assert(c.Accounts.select(local,"legacy","sample").version == 7)
	var owner: Dictionary = c.Accounts.select(local,"legacy","sample", "18")
	var again: Dictionary = c.Accounts.select(owner,"renamed","sample","18")
	assert(again.slot == "legacy" and again.version == 7)
	assert(c.Accounts.select(owner,"legacy","new","19").slot != "legacy")
	assert(c.Accounts.select(owner,"Legacy","new","20").slot == "Legacy")
	var url: String = c.base_url
	c.base_url = "http://example.invalid"
	assert((await c.get_config()).code == 0)
	c.base_url = url
	assert((await c.put_save({"balance":0,"probe":"a".repeat(5242881)},0)).code == 413)
	assert((await c.put_save({"balance":1.5},0)).code == 422)
	assert((await c.put_save({"balance":-1},0)).code == 422)
	print("stable ID / case / cleartext / body limit PASS")
	var dir := root_path.path_join("profiles")
	assert(DirAccess.make_dir_absolute(dir) == OK)
	assert(c.Store.write(dir.path_join("save01.json." + "alice".sha256_text()),{}))
	assert(preload("res://scripts/save_paths.gd").prepare(dir,"",""))
	print("legacy account + logout + portable slots PASS")
	c.base_url = "http://127.0.0.1:" + OS.get_cmdline_user_args()[0]
	create_timer(33).timeout.connect(func(): print("TIMEOUT ",c.status); quit(3))
	node_added.connect(bind)
	scene_changed.connect(loaded)
	assert(change_scene_to_file("res://scenes/casino_app.tscn") == OK)
	await scene_changed
	c.panel.close()
	var guest: String = c.wallet.storage_path
	c.wallet.balance = 4567
	assert(c.wallet.save_state())
	await ready_account("alice")
	var first: String = c.wallet.storage_path
	assert(first != guest and c.wallet.balance == 12000)
	c.wallet.balance += 7
	assert(c.wallet.save_state())
	c.panel.events()
	c.panel._claim("good")
	c.panel._claim("good")
	assert(c.claiming and not c.can_switch())
	assert(await c.redeem("good") == "正在同步，请稍候")
	while c.claiming:
		await process_frame
	assert(c.wallet.balance == 17007 and c.state.version == 2)
	assert(c.panel.message.text.contains("领取成功"))
	c.panel.close()
	print("preflush + save_not_initialized + full snapshot + single credit PASS")
	print(await c.redeem("lost"))
	assert(c.wallet.balance == 22007)
	print(await c.redeem("race"))
	assert(c.wallet.balance == 27007 and c.wallet.claimed.size() == 3)
	assert(c.wallet.save_manual_slot())
	for id in ["disabled","missing","invalid","broken"]:
		print(id," ",await c.redeem(id))
		assert(c.state.token != "" and c.wallet.balance == 27007)
	print("lost response, conflict, 403/404/422/500 PASS")
	assert(c.state.uid == "1")
	var peer := preload("res://scripts/server_client.gd").new()
	root.add_child(peer)
	peer.base_url = c.base_url
	peer.state.token = (await peer.login("alice","sample-pass")).body.token
	var old_token: String = c.state.token
	var endpoint: String = c.base_url
	c.base_url = "http://127.0.0.1:1"
	assert((await c.logout()).contains("仅在本机") and c.state.token == old_token)
	c.base_url = endpoint
	c.panel.confirm_exit(false)
	c.panel._exit_account(false,false)
	await scene_changed
	assert((await peer.get_save()).code == 200)
	peer.state.token = old_token
	assert((await peer.get_save()).code == 401)
	assert((await peer._request("logout",HTTPClient.METHOD_POST,{},true)).code == 401)
	peer.queue_free()
	print("offline logout / revoked token / other session PASS")
	assert(c.wallet.storage_path == guest and c.wallet.balance == 4567)
	await ready_account("bob")
	assert(c.wallet.storage_path != first and c.wallet.balance == 12000 and c.wallet.manual_snapshot().is_empty())
	assert(await c.logout() == "")
	await scene_changed
	await ready_account("alice")
	assert(c.wallet.storage_path == first and c.wallet.balance == 27007 and not c.wallet.manual_snapshot().is_empty())
	c.manual_sync()
	while c.busy:
		await process_frame
	assert(c.state.synced > 0)
	print("guest / alice / bob + manual slot isolation PASS")
	current_scene.open_settings("account")
	await process_frame
	assert(current_scene.modal.has_node("SettingsTab_account"))
	current_scene.close_modal()
	print(await c.redeem("expired"))
	assert(c.state.token == "" and c.panel.mode == "login")
	print("MEMBER PASS")
	quit()
