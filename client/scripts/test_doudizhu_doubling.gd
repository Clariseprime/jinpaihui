extends SceneTree
const Model=preload("res://scripts/doudizhu_model.gd")
var failures:=0

class MemoryWallet:
	extends "res://scripts/blackjack_session.gd"
	var fail_save:=false
	func save_state() -> bool: return not fail_save

func _initialize() -> void: run.call_deferred()
func check(ok: bool,label: String) -> void:
	print("DOUBLE ","PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func ready(model: Node) -> void:
	while model.busy: await process_frame
func model_for(wallet: Node) -> Node:
	var model:=Model.new()
	model.wallet=wallet
	root.add_child(model)
	return model
func run() -> void:
	var wallet:=MemoryWallet.new()
	wallet.cash_balance=12000
	wallet.persistence=false
	root.add_child(wallet)
	wallet.persistence=true
	var initial:=wallet.snapshot().duplicate(true)
	var model:=model_for(wallet)
	check(model.start_round("20261118"),"start round")
	await ready(model)
	check(not model.choose_double(2,0),"reject before landlord")
	var steps:=0
	while not model.in_doubling() and steps<20:
		steps+=1
		model.submit({"type":"redeal"} if model.view.phase=="redeal_pending" else model.suggested)
		await ready(model)
	check(model.in_doubling(),"enter doubling before first play")
	check(not model.submit(model.suggested),"block playing until all three decide")
	var first_seat: int=model.doubling_seat()
	var second_seat: int=(first_seat+1)%3
	check(model.choose_double(4,second_seat),"another seat can choose before the first seat")
	wallet.fail_save=true
	check(not model.choose_double(2,first_seat),"failed save rejects choice")
	check(wallet.doudizhu_state.doubling.cursor==1,"failed choice rolls back cursor")
	wallet.fail_save=false
	check(model.choose_double(2,first_seat),"first seat selects x2 independently")
	check(not model.choose_double(4,first_seat),"same seat cannot choose twice")
	check(model.double_choice_pending(model.doubling_seat()),"third seat remains pending for snapshot")
	check(Model.double_product(wallet.doudizhu_state)==8,"seat choices multiply")
	var pending: Variant=JSON.parse_string(JSON.stringify(wallet.snapshot()))
	check(Model.valid_state(pending.doudizhu_state),"mid-doubling JSON state valid")
	var legacy: Dictionary=pending.duplicate(true)
	legacy.doudizhu_state.erase("doubling")
	legacy.doudizhu_state.erase("ai_difficulty")
	var legacy_wallet:=MemoryWallet.new()
	legacy_wallet.persistence=false
	root.add_child(legacy_wallet)
	check(legacy_wallet.restore(legacy),"legacy playing save without doubling remains valid")
	var legacy_model:=model_for(legacy_wallet)
	await ready(legacy_model)
	check(not legacy_model.in_doubling(),"legacy active round does not insert a new doubling phase")
	legacy_model.queue_free()
	legacy_wallet.queue_free()
	await process_frame
	model.queue_free()
	await process_frame
	check(wallet.restore(pending),"restore wallet during doubling")
	model=model_for(wallet)
	await ready(model)
	check(model.in_doubling() and int(wallet.doudizhu_state.doubling.cursor)==2,"resume only undecided seat")
	check(model.choose_double(1,model.doubling_seat()),"final seat opts out")
	check(not model.in_doubling() and Model.double_product(wallet.doudizhu_state)==8,"begin playing with x8 product")
	steps=0
	while not model.logic.settlement().ok and steps<300:
		steps+=1
		await ready(model)
		check(model.submit(model.suggested),"play "+str(steps))
	wallet.fail_save=true
	await ready(model)
	check(model.save_failed and wallet.cash_balance==initial.cash_balance,"failed multiplied settlement rolls back funds")
	check(wallet.player_profile.games.doudizhu.count==0 and not wallet.doudizhu_state.has("host_settlement"),"failed settlement rolls back stats and receipt")
	wallet.fail_save=false
	check(model.settle(),"retry settlement")
	var raw: Dictionary=model.logic.settlement().settlement
	var result: Dictionary=wallet.doudizhu_state.host_settlement
	var bottom:=Model.bottom_multiplier(wallet.doudizhu_state.snapshot.bottom,wallet.doudizhu_state)
	var expected_multiplier:=mini(16,int(raw.multiplier)*8*Model.auction_product(wallet.doudizhu_state)*bottom)
	check(int(result.multiplier)==expected_multiplier,"cap applies after multiplying choices and game events")
	var unit:=int(raw.base_stake)*expected_multiplier
	for seat in 3:
		var expected:=unit*(2 if seat==int(raw.landlord_seat) else 1)
		check(absi(int(result.seat_deltas[seat]))==expected,"seat exact amount "+str(seat))
	check(int(result.seat_deltas[0])+int(result.seat_deltas[1])+int(result.seat_deltas[2])==0,"multiplied payout remains zero sum")
	check(wallet.cash_balance==int(initial.cash_balance)+int(result.seat_deltas[0]),"apply player net once")
	var after: int=wallet.cash_balance
	check(model.settle() and wallet.cash_balance==after and wallet.player_profile.games.doudizhu.count==1,"retry cannot pay twice")
	check(Model.valid_state(JSON.parse_string(JSON.stringify(wallet.doudizhu_state))),"paid receipt JSON round trip")
	var bad: Dictionary=wallet.doudizhu_state.duplicate(true)
	bad.host_settlement.multiplier+=1
	check(not Model.valid_state(bad),"reject tampered settlement")
	bad=wallet.doudizhu_state.duplicate(true)
	bad.doubling.choices[0]=3
	check(not Model.valid_state(bad),"reject unsupported factor")
	model.queue_free()
	wallet.queue_free()
	await process_frame
	print("DOUBLE SUMMARY failures=",failures)
	quit(0 if failures==0 else 1)
