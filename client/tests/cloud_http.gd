extends SceneTree

const Rules = preload("res://scripts/cloud_rules.gd")
class TestWallet extends "res://scripts/blackjack_session.gd":
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass

var closing := false
var installed := {}
var wallet := TestWallet.new()

func cloud_safe() -> bool:
	return true

func install_cloud(data: Dictionary) -> bool:
	installed = data.duplicate(true)
	return wallet.write_snapshot(wallet.storage_path,data)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var client := root.get_node("ServerClient")
	client.base_url = "http://127.0.0.1:" + OS.get_cmdline_user_args()[0]
	var prefix := OS.get_temp_dir().path_join("jph-mock-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	client.path = prefix + ".session"
	wallet.storage_path = prefix + ".save"
	root.add_child(wallet)
	assert(wallet.restore(JSON.parse_string(FileAccess.get_file_as_string("res://tests/legacy_029.json"))))
	assert(wallet.save_state())
	assert(Rules.timestamp("2024-01-01T08:00:00.5+08:00") == Rules.timestamp("2024-01-01T00:00:00Z")+0.5)
	assert(not Rules.newer("0.2.10","0.3.0"))
	client.attach(self,wallet)
	assert(await client.authenticate("taken","abcdef",true) == "用户名已被注册")
	assert((await client.register("test","abcdef")).code == 200)
	assert(await client.authenticate("test","abcdef",false) == "")
	client.panel.close()
	while not client.verified or not client.version_checked:
		await process_frame
	assert(client.panel.mode == "update")
	client.panel.close()
	client.panel.events()
	assert(client.claim("festival") == "获得 33 筹码")
	assert(client.claim("festival") == "已领取")
	client.panel.close()
	await create_timer(1.0).timeout
	assert(client.state.version == 1)
	wallet.save_state()
	await create_timer(2.3).timeout
	assert(not client.conflict)
	while installed.is_empty():
		await process_frame
	assert(installed.balance == 15000 and installed.claimed.size() == 2)
	assert(wallet.load_state())
	wallet.live_saved.disconnect(client._saved)
	client.attach(self,wallet)
	while client.state.version != 3:
		await process_frame
	wallet.balance += 1
	assert(wallet.save_state())
	while client.state.version != 4:
		await process_frame
	assert(wallet.load_state() and wallet.claimed.size() == 2)
	# 模拟重启并从上一次确认的旧档恢复，验证自动登录和云端更新。
	var old := wallet.snapshot()
	old.balance = 12000
	assert(wallet.write_snapshot(wallet.storage_path,old))
	client.state.hash = Rules.digest(old)
	client.state.version = 3
	assert(client.Store.write(client.path,client.state))
	wallet.live_saved.disconnect(client._saved)
	var fresh := preload("res://scripts/server_client.gd").new()
	root.add_child(fresh)
	fresh.base_url = client.base_url
	fresh.path = client.path
	installed.clear()
	fresh.attach(self,wallet)
	while not fresh.verified or fresh.checking:
		await process_frame
	assert(installed.balance == 15001 and fresh.state.version == 4)
	assert(wallet.load_state())
	fresh.queue_free()
	client.state.token = "invalid"
	await client._sync()
	assert(client.state.token == "" and client.panel.mode == "login")
	print("CLOUD PASS")
	quit()
