extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Model = preload("res://scripts/doudizhu_model.gd")
const Profile = preload("res://scripts/player_profile.gd")
const Screen = preload("res://scripts/doudizhu_screen.gd")
const Auction = preload("res://scripts/doudizhu_auction.gd")
var failures := 0

class MemoryWallet:
	extends "res://scripts/blackjack_session.gd"
	var fail_save := false
	func save_state() -> bool:
		return not fail_save and (activity_cycles.is_empty() or super.save_state())

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok: print("HOST PASS ", label)
	else:
		failures += 1
		print("HOST FAIL ", label)

func ready_model(wallet: Node) -> Node:
	var model := Model.new()
	model.wallet = wallet
	root.add_child(model)
	return model

func wait_ready(model: Node) -> void:
	var timeout := Time.get_ticks_msec()+30000
	while model.busy and Time.get_ticks_msec()<timeout:
		await process_frame
	while model.in_doubling():
		check(model.choose_double(1,model.doubling_seat()),"finish no-double option")
	check(not model.busy,"worker completed")

func run() -> void:
	var auction_probe:=Model.Logic.new()
	var probe_created: Dictionary=auction_probe.create({"round_id":"host-auction-queue","ruleset_id":"classic_call_rob_v1","seed":"91234","starting_bidder":0,"base_stake":100,"multiplier_cap":16,"difficulty":"新手"})
	var probe_snapshot: Dictionary=auction_probe.export_snapshot().snapshot
	var probe_auction: Dictionary=Auction.fresh(0)
	probe_auction=Auction.advance(probe_auction,0,true)
	var queued_seat:=Auction.current(probe_auction)
	var queued_result: Dictionary=Model._compute(probe_snapshot,"中级",probe_auction,false)
	check(probe_created.ok and bool(queued_result.get("decision",{}).get("ok",false)) and int(queued_result.get("view",{}).get("current_seat",-1))==queued_seat,"auction AI receives queued seat and returns a legal decision")
	var player_auto:=Model._compute(probe_snapshot,"顶富",Auction.fresh(0),true)
	var player_veteran:=Model._compute(probe_snapshot,"老手",Auction.fresh(0),false)
	check(JSON.stringify(player_auto.get("decision",{}))==JSON.stringify(player_veteran.get("decision",{})),"hosted player at top tier uses veteran decisions")
	var npc_auto:=Model._compute(probe_snapshot,"顶富",probe_auction,true)
	var npc_top:=Model._compute(probe_snapshot,"顶富",probe_auction,false)
	check(JSON.stringify(npc_auto.get("decision",{}))==JSON.stringify(npc_top.get("decision",{})),"autoplay leaves NPC difficulty unchanged")
	check(Model.host_tier_below("新手")=="新手","host novice stays novice")
	check(Model.host_tier_below("中级")=="新手","host intermediate steps down")
	check(Model.host_tier_below("老手")=="中级","host veteran steps down")
	check(Model.host_tier_below("顶富")=="老手","host top steps down")
	for tier in ["新手","中级","老手","顶富"]:
		var tier_wallet:=MemoryWallet.new()
		tier_wallet.cash_balance=12000
		tier_wallet.persistence=false
		root.add_child(tier_wallet)
		var tier_model:=ready_model(tier_wallet)
		check(tier_model.configure_difficulty(tier,tier),"select tier "+tier)
		check(tier_model.start_round("20261116"),"start tier "+tier)
		await wait_ready(tier_model)
		var candidates := 1
		check(tier_wallet.doudizhu_state.snapshot.deal_policy.scoring_basis==Model.Logic.RANDOM_DEAL_POLICY,"classic shuffle "+tier)
		check(tier_wallet.doudizhu_state.ai_difficulty==tier and tier_wallet.doudizhu_state.snapshot.difficulty==tier and int(tier_wallet.doudizhu_state.snapshot.deal_policy.candidate_count)==candidates,"selected deal and AI tier persisted "+tier)
		tier_model.queue_free()
		tier_wallet.queue_free()
		await process_frame
	var history: Array=[{"move":{"type":"play"}},{"move":{"type":"pass"}},{"move":{"type":"pass"}}]
	check(Screen.visible_trick(history).is_empty(),"clear displayed cards after two passes")
	history.append({"move":{"type":"play"}})
	check(Screen.visible_trick(history).size()==1,"restored view excludes previous trick")
	history.append({"move":{"type":"pass"}})
	check(Screen.visible_trick(history).size()==2,"one pass keeps current trick visible")
	var wallet := MemoryWallet.new()
	wallet.cash_balance=12000
	wallet.persistence = false
	root.add_child(wallet)
	wallet.persistence = true
	var activity_test_path := "user://activity-ddz-review-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	wallet.storage_path = activity_test_path
	var now := Time.get_unix_time_from_system()
	wallet.activity_cycles = {4: {"id": "role-test", "start": now - 30, "end": now + 600, "rewards": {}}}
	var before := wallet.snapshot().duplicate(true)
	var legacy: Dictionary = before.player_profile.duplicate(true)
	legacy.games.erase("doudizhu")
	check(Profile.valid(Profile.upgrade(legacy)),"old profile adds empty doudizhu without changing achievements")
	var model := ready_model(wallet)
	check(Screen.straight_from_range([32,24,20,21,16,12,8,4],32)==[4,8,12,16,20,24],"drag drops stray J and duplicate 8 over a single-card target")
	check(Screen.straight_from_range([44,40,36,32,28,24,48,52],44)==[24,28,32,36,40,44],"drag excludes 2 and joker from the straight")
	check(model.configure_difficulty("新手","老手"),"configure independent deal and AI tiers")
	wallet.fail_save = true
	check(not model.start_round("20261115"),"failed initial save does not start a round")
	check(wallet.cash_balance==before.cash_balance and wallet.doudizhu_state.is_empty(),"failed initial save leaves funds and state untouched")
	wallet.fail_save = false
	check(model.start_round("20261115"),"start funded round")
	await wait_ready(model)
	check(wallet.cash_balance==before.cash_balance,"no upfront debit with net-delta settlement")
	check(wallet.doudizhu_state.ai_difficulty=="老手" and int(wallet.doudizhu_state.snapshot.deal_policy.candidate_count)==1,"selected AI tier with fair deal persisted")
	check(not model.configure_difficulty("顶富","顶富"),"cannot change difficulty during active round")
	check(not model.can_leave(),"unfinished round requires explicit discard before replacement")
	check(not model.submit({"type":"bid","score":"1"}),"reject type-coerced command input")
	var pre_action := JSON.stringify(wallet.doudizhu_state)
	wallet.fail_save = true
	check(not model.submit(model.suggested),"failed action save rejected")
	check(JSON.stringify(wallet.doudizhu_state)==pre_action,"failed action restores snapshot")
	wallet.fail_save = false
	var count := 0
	while not model.logic.settlement().ok and count<300:
		count += 1
		await wait_ready(model)
		if model.view.phase=="redeal_pending": model.submit({"type":"redeal"})
		else: check(model.submit(model.suggested),"legal action "+str(count))
	# Fail only final settlement; last action and its finished snapshot are already saved.
	wallet.fail_save = true
	await wait_ready(model)
	check(model.save_failed and wallet.doudizhu_state.status=="active","failed settlement remains recoverable")
	check(wallet.cash_balance==before.cash_balance and wallet.player_profile.games.doudizhu.count==0,"failed settlement rolls back funds and stats")
	check(wallet.activity_progress.is_empty() and wallet.pending_activity_events.is_empty(),"failed settlement leaves activity progress unchanged")
	var pending := wallet.snapshot().duplicate(true)
	var seats: Array = pending.doudizhu_state.npc_seats
	check(seats.size() == 2 and Model.Roster.avatar(seats[0]) != Model.Roster.avatar(seats[1]),"random seats contain distinct portraits")
	check(wallet.doudizhu_npc_accounts == pending.doudizhu_npc_accounts,"persistent NPC balances are part of snapshot")
	check(Model.valid_state(pending.doudizhu_state),"finished but unpaid snapshot valid")
	model.queue_free()
	await process_frame
	wallet.fail_save = false
	model = ready_model(wallet)
	await wait_ready(model)
	check(model.ai_difficulty=="老手","restart preserves selected AI tier")
	check(model.can_leave() and wallet.player_profile.games.doudizhu.count==1,"restart settles pending round once")
	var deltas: Array = wallet.doudizhu_state.host_settlement.seat_deltas
	check(wallet.cash_balance==int(before.cash_balance)+int(deltas[0]) and wallet.balance==before.balance and wallet.npc_banks==before.npc_banks,"cash delta applied once without affecting chips")
	check(wallet.doudizhu_npc_accounts[seats[0]] == int(pending.doudizhu_npc_accounts[seats[0]]) + int(deltas[1]) and wallet.doudizhu_npc_accounts[seats[1]] == int(pending.doudizhu_npc_accounts[seats[1]]) + int(deltas[2]),"NPC deltas applied once")
	check(int(deltas[0])+int(deltas[1])+int(deltas[2])==0,"integer zero sum")
	var after := wallet.snapshot().duplicate(true)
	model.settle()
	check(JSON.stringify(wallet.snapshot().player_profile)==JSON.stringify(after.player_profile) and wallet.cash_balance==after.cash_balance,"repeat settlement does not pay or record twice")
	var activity_counts: Dictionary = wallet.activity_progress.get("role-test", {}).get("counts", {})
	var player_role := "landlord" if int(wallet.doudizhu_state.host_settlement.landlord_seat) == 0 else "farmer"
	check(activity_counts.get("play:doudizhu") == 1 and activity_counts.get("role:" + player_role) == 1
		and activity_counts.has("cash_win") == (int(deltas[0]) > 0), "activity records real role and positive cash result once")
	wallet.activity_cycles.clear()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(activity_test_path + suffix):
			DirAccess.remove_absolute(activity_test_path + suffix)
	check(Profile.valid(wallet.player_profile),"new profile validates")
	var restored := MemoryWallet.new()
	restored.persistence = false
	root.add_child(restored)
	var parsed: Variant = JSON.parse_string(JSON.stringify(after))
	check(restored.restore(parsed),"full wallet JSON round trip")
	check(restored.doudizhu_npc_accounts == wallet.doudizhu_npc_accounts, "NPC bank balances survive reload")
	check(restored.cash_balance==wallet.cash_balance and restored.player_profile.games.doudizhu.count==1,"JSON restore preserves funds and stats")
	var bad: Dictionary = after.doudizhu_state.duplicate(true)
	bad.settlement_id="wrong"
	check(not Model.valid_state(bad),"reject mismatched settlement receipt")
	model.queue_free()
	await process_frame
	model=ready_model(wallet)
	await wait_ready(model)
	check(wallet.cash_balance==after.cash_balance and wallet.player_profile.games.doudizhu.count==1,"settled restart cannot duplicate payment")
	check(model.start_round("20261116"),"next round after settlement")
	await wait_ready(model)
	var guard := 0
	while int(model.view.current_seat)!=0 and guard<10:
		guard+=1
		model.submit(model.suggested)
		await wait_ready(model)
	var revision: int = model.view.revision
	model.active=true
	model.paused=true
	var remaining: float = model.remaining
	model._process(31.0)
	check(model.remaining==remaining and int(model.view.revision)==revision,"settings pause freezes countdown and action")
	model.paused=false
	model._process(31.0)
	check(model.busy,"30 second timeout submits legal action")
	model.active=false
	await wait_ready(model)
	check(int(model.view.revision)==revision+1,"timeout advances exactly once")
	check(wallet.cash_balance==after.cash_balance,"next unfinished round does not affect funds")
	model.automatic=true
	model.active=true
	model.npc_delay=0.0
	model._process(0.01)
	check(model.busy,"autoplay schedules legal action")
	model.active=false
	await wait_ready(model)
	model.queue_free()
	wallet.queue_free()
	restored.queue_free()
	await process_frame
	print("HOST SUMMARY failures=",failures)
	quit(0 if failures==0 else 1)
