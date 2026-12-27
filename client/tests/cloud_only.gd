extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var dir := OS.get_environment("JPH_INBOX_TEST").replace("\\","/")
	var port := OS.get_environment("JPH_INBOX_PORT")
	if DisplayServer.get_name()!="headless" or not dir.get_file().begins_with("jph-inbox-") or not port.is_valid_int() or not FileAccess.file_exists(dir+"/fixture.ok") or not OS.get_user_data_dir().replace("\\","/").begins_with(dir+"/"):
		quit(2)
		return
	create_timer(28).timeout.connect(func():print("CLOUD TIMEOUT");quit(2))
	var c=root.get_node("ServerClient")
	c.base_url="http://127.0.0.1:"+port
	c.path=dir+"/cloud.json"
	c.require_cloud()
	assert(change_scene_to_file("res://scenes/casino_app.tscn")==OK)
	while not c.started:await process_frame
	assert(paused and c.panel.mode=="login")
	c.panel.back()
	assert(c.panel.mode=="login")
	var reason=await c.authenticate("only_test","test-only-pass",true)
	print("login ",reason)
	assert(reason=="")
	c.panel.close()
	while not c.verified or paused or c.busy:await process_frame
	print("cloud init ",c.state.version)
	assert(c.wallet.storage_path=="cloud://live" and not c.wallet.save_manual_slot())
	c.wallet.balance=16789
	assert(c.wallet.save_state())
	assert(await c.flush_cloud())
	var read=await c.get_save()
	assert(read.body.data.balance==16789)
	print("cloud saved")
	while c.checking or c.inbox.loading:await process_frame
	var original=c.base_url
	c.base_url="http://127.0.0.1:1"
	var failed=await c.get_config()
	assert(failed.code==0)
	c.base_url=original
	assert(paused and c.meter.bars.level==0)
	c.manual_sync()
	while paused:await process_frame
	assert(c.verified and c.meter.bars.level>0)
	print("cloud resumed")
	c.Store.live.clear()
	c.bootstrap=true
	c.verified=false
	var old=current_scene
	assert(reload_current_scene()==OK)
	while current_scene==old or not c.verified or paused or c.busy or not is_instance_valid(current_scene) or current_scene.closing:await process_frame
	assert(c.wallet.balance==16789 and not FileAccess.file_exists("user://casino_save_v1.json"))
	while c.checking or c.inbox.loading:await process_frame
	assert(await c.logout()=="")
	while not paused or c.panel.mode!="login":await process_frame
	assert(c.state.token=="")
	assert(await c.authenticate("only_test","test-only-pass",false)=="")
	c.panel.close()
	while paused or not c.verified or c.busy or not is_instance_valid(current_scene) or current_scene.closing:await process_frame
	assert(c.wallet.balance==16789)
	print("cloud login restored")
	c.wallet.balance=16790
	assert(c.wallet.save_state())
	await current_scene.request_shutdown()
	assert(c.due<0 and c.verified)
	print("CLOUD ONLY PASS")
