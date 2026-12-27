extends SceneTree
const Model=preload("res://scripts/doudizhu_model.gd")

class MemoryWallet:
	extends "res://scripts/blackjack_session.gd"
	var fail_save:=false
	var writes:=0
	func save_state() -> bool:
		writes+=1
		return not fail_save

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var wallet:=MemoryWallet.new()
	wallet.cash_balance=12000
	wallet.persistence=false
	root.add_child(wallet)
	wallet.persistence=true
	wallet.identity_profile.current = 2
	wallet.identity_profile.highest = 2
	var money_before: int=wallet.cash_balance
	var banks_before: Dictionary=wallet.doudizhu_cash_banks.duplicate(true)
	var profile_before: Dictionary=wallet.player_profile.duplicate(true)
	var model:=Model.new()
	model.wallet=wallet
	root.add_child(model)
	wallet.fail_save=true
	assert(not model.discard_round() and not model.has_round() and not model.busy)
	wallet.fail_save=false
	assert(model.configure_difficulty("老手","老手") and not model.has_round())
	assert(model.start_round("2026111601"))
	assert(model.discard_round())
	await process_frame
	assert(not model.has_round() and model.view.is_empty() and model.worker==null and not model.busy)
	assert(wallet.cash_balance==money_before and wallet.doudizhu_cash_banks==banks_before and wallet.player_profile==profile_before)
	assert(model.start_round("2026111602"))
	while model.busy: await process_frame
	var state: Dictionary=wallet.doudizhu_state.duplicate(true)
	wallet.fail_save=true
	assert(not model.discard_round() and wallet.doudizhu_state==state)
	wallet.fail_save=false
	while model.busy: await process_frame
	# Stale worker result, failed automatic auction save and synchronous signal reentry.
	var stale:=Model._compute(state.snapshot,"老手",state.auction)
	stale.round_id="old-round"
	model._accept_view(stale)
	assert(model.busy and model.view.is_empty())
	while model.busy: await process_frame
	assert(model.view.round_id==state.snapshot.round_id)
	model.active=true
	model.automatic=true
	model.npc_delay=0
	wallet.fail_save=true
	var writes:=wallet.writes
	for i in 60: model._process(1.0/60.0)
	assert(wallet.writes==writes+1 and wallet.doudizhu_state==state)
	model.automatic=false
	model.active=false
	wallet.fail_save=false
	var duplicate: Array=[]
	var action:Dictionary=model.suggested.duplicate(true)
	model.action_applied.connect(func(_events): duplicate.append(model.submit(action)),CONNECT_ONE_SHOT)
	assert(model.submit(action))
	assert(duplicate==[false])
	while model.busy: await process_frame
	assert(wallet.doudizhu_state.auction.choices.size()==1)
	assert(model.discard_round() and Model.valid_state(wallet.doudizhu_state))
	print("RETRY PASS stale discarded, 60 ticks one write, synchronous duplicate rejected")
	assert(model.configure_difficulty("新手","新手") and not model.has_round())
	assert(wallet.cash_balance==money_before and wallet.doudizhu_cash_banks==banks_before and wallet.player_profile==profile_before)
	model.queue_free()
	wallet.queue_free()
	await process_frame
	print("DOUDIZHU_DEPARTURE PASS worker_result_discarded=true save_rollback=true funds_unchanged=true no_record=true manual_start=true")
	quit()
