extends SceneTree

# 只允许隔离回环测试。模拟服务器成功写入但客户端丢失一次回包。
class Client extends "res://scripts/server_client.gd":
	var lose := false
	var offline := false
	var limited := false
	var exhausted_calls := 0
	func _request(endpoint: String,method: int,body := {},auth := false) -> Dictionary:
		if endpoint == "redeem" and body.id == "EXHAUSTED":
			exhausted_calls += 1
			return {"code":409,"body":{"detail":"已领完","version":body.version}}
		if offline:
			return {"code":0,"body":{}}
		if limited and endpoint == "mail":
			return {"code":404,"body":{"detail":"Not Found"}}
		var reply := await super._request(endpoint,method,body,auth)
		if lose and endpoint == "mail/claim":
			lose = false
			return {"code":0,"body":{}}
		return reply

class Wallet extends "res://scripts/blackjack_session.gd":
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass

var closing := false
var test_mode := false
var current: Node
var player_guide: Control
var welcome_overlay: Control

func account_safe() -> bool:
	return true
var w = Wallet.new()
var client = Client.new()

func cloud_safe() -> bool:
	return true

func install_cloud(data: Dictionary) -> bool:
	return w.write_snapshot(w.storage_path,data) and w.load_state()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var dir := OS.get_environment("JPH_INBOX_TEST").replace("\\","/")
	var port := OS.get_environment("JPH_INBOX_PORT")
	if DisplayServer.get_name() != "headless" or not dir.get_file().begins_with("jph-inbox-") or not port.is_valid_int() or not FileAccess.file_exists(dir+"/fixture.ok"):
		quit(2)
		return
	create_timer(36).timeout.connect(func(): print("TIMEOUT"); quit(3))
	current = root
	root.add_child(client)
	client.base_url = "http://127.0.0.1:"+port
	client.path = dir+"/session.json"
	w.storage_path = dir+"/wallet.json"
	root.add_child(w)
	assert(w.restore(JSON.parse_string(FileAccess.get_file_as_string("res://tests/legacy_029.json"))))
	assert(w.save_state())
	client.attach(self,w)
	client.set_process(false)
	assert(await client.authenticate("inbox_test","test-only-pw",true) == "")
	client.panel.close()
	await client._sync()
	while client.checking:
		await process_frame
	assert(client.verified)
	var start := int(w.balance)
	var inbox = client.inbox
	await inbox.refresh(client)
	assert(inbox.letters().size()==2 and inbox.announcements(client).size()==1)
	client._notify_lobby()
	assert(client.panel.mode=="inbox" and client.panel.shade.tab=="news")
	client.panel.back()
	client._notify_lobby()
	assert(client.panel.mode=="")
	print("PASS announcement opens once")
	client.panel.center("mail")
	var view = client.panel.shade
	assert(view.selected=="M1")
	view.find_child("news",true,false).pressed.emit()
	assert(view.tab=="news")
	inbox.reset(client)
	assert(inbox.count(client)==0)
	await inbox.refresh(client)
	assert(inbox.count(client)==2)
	client.panel.close()
	print("PASS read markers, tabs, filters")
	w.balance+=5
	assert(w.save_state())
	client.lose=true
	client.panel.center("mail")
	view = client.panel.shade
	var take = view.find_child("TakeMail",true,false)
	take.pressed.emit()
	take.pressed.emit()
	assert(view.pending and w.has_meta(&"cloud_reward_lock"))
	assert(not client.Tx.commit(w,{"balance":start+9999}))
	assert(not w.save_state() and w.balance==start+5)
	while view.pending:
		await process_frame
	assert(not w.has_meta(&"cloud_reward_lock"))
	print("PASS wallet locked during request and released after receipt")
	print("retry ",view.result)
	assert(view.result.contains("已领取"))
	client.panel.close()
	assert(w.balance==start+105 and client.state.version==3)
	assert(not client.claiming and client.verified and w.load_state() and w.balance==start+105)
	await inbox.refresh(client)
	assert(inbox.letters()[0].claimed)
	assert((await inbox.take(client,"mail","M1")).contains("已领取"))
	assert((await inbox.take(client,"mail","M2")).contains("已确认"))
	print("PASS flush, lost receipt, duplicate, zero attachment")
	var peer: Dictionary = await client.get_save()
	assert((await client.put_save(peer.body.data,int(peer.body.version))).code==200)
	client.panel.center("code")
	view = client.panel.shade
	view.entry.text = "free2026"
	view.find_child("TakeCode",true,false).pressed.emit()
	view.entry.text_submitted.emit("free2026")
	while view.pending:
		await process_frame
	assert(view.result.contains("成功") and view.entry.text=="")
	client.panel.close()
	assert(w.balance==start+155)
	assert((await inbox.take(client,"code","FREE2026")).contains("已领取"))
	assert((await inbox.take(client,"code","NONEXIST")).contains("无效"))
	assert(w.balance==start+155 and client.state.version==6)
	assert((await inbox.take(client,"code","EXHAUSTED")).contains("用完"))
	assert(client.exhausted_calls==1 and not w.has_meta(&"cloud_reward_lock"))
	print("PASS code, 409, idempotence, exhausted single attempt")
	client.offline=true
	await inbox.refresh(client)
	assert(inbox.letters().size()==2 and inbox.hint!="")
	await inbox.take(client,"code","OFFLINE1")
	assert(not w.has_meta(&"cloud_reward_lock") and not client.claiming and w.balance==start+155)
	client.offline=false
	await client._sync()
	assert(client.verified)
	client.limited=true
	await inbox.refresh(client)
	assert(inbox.unavailable)
	client.limited=false
	await inbox.refresh(client)
	assert(not inbox.unavailable)
	client.state.token="invalid"
	await inbox.refresh(client)
	assert(client.state.token=="" and client.panel.mode=="login" and inbox.items.is_empty())
	assert(await client.authenticate("suspended","test-only-pw",false)=="账号已停用，请联系管理员或切换账号")
	assert(await client.authenticate("another","test-only-pw",true)=="")
	assert(inbox.seen.is_empty() and inbox.items.is_empty())
	client._cooldown("redeem",HTTPClient.METHOD_POST,{"retry_after":3},PackedStringArray(["Retry-After: 12"]))
	assert(client.wait_seconds("redeem",HTTPClient.METHOD_POST)==12)
	assert((await client._request("redeem",HTTPClient.METHOD_POST,{"id":"COOLDOWN","version":1},true)).code==429)
	assert(client.wait_seconds("mail",HTTPClient.METHOD_GET)==0)
	print("INBOX PASS offline, 404, 401, 403, account isolation, 429 cooldown")
	quit()
