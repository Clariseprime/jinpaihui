extends SceneTree
const Auction=preload("res://scripts/doudizhu_auction.gd")
const Model=preload("res://scripts/doudizhu_model.gd")
var terminal_paths:=0

class MemoryWallet:
	extends "res://scripts/blackjack_session.gd"
	var fail_save:=false
	func save_state() -> bool: return not fail_save

func _initialize() -> void: run.call_deferred()

func enumerate_choices(value: Dictionary) -> void:
	var phase: String="bidding" if value.stage in ["call","rob"] else ("playing" if value.stage=="done" else "redeal_pending")
	assert(Auction.valid(JSON.parse_string(JSON.stringify(value)),value.start,phase,value.leader))
	assert(value.choices.size()<=6)
	if value.stage in ["done","redeal"]:
		terminal_paths+=1
		return
	for take in [false,true]:
		var next:=Auction.advance(value,Auction.current(value),take)
		assert(not next.is_empty())
		enumerate_choices(next)

func wait_ready(model: Node) -> void:
	while model.busy: await process_frame

func choice(model: Node,take: bool) -> void:
	assert(model.submit({"type":"call_landlord" if model.view.auction.stage=="call" else "rob_landlord","take":take}))
	await wait_ready(model)

func run() -> void:
	for start in 3: enumerate_choices(Auction.fresh(start))
	var value:=Auction.fresh(0)
	assert(Auction.advance(value,1,true).is_empty() and value.choices.is_empty())
	value=Auction.advance(value,0,true)
	assert(Auction.current(value)==2)
	value=Auction.advance(value,2,true)
	assert(Auction.current(value)==1)
	value=Auction.advance(value,1,false)
	assert(Auction.current(value)==0 and value.returned)
	value=Auction.advance(value,0,false)
	assert(value.stage=="done" and value.leader==2 and value.rob_count==1)
	var declined:=Auction.advance(Auction.fresh(0),0,false)
	var after_call:=Auction.advance(declined,2,true)
	assert(after_call.queue==[1] and Auction.advance(after_call,0,true).is_empty())
	var last_caller:=Auction.advance(Auction.advance(declined,2,false),1,true)
	assert(last_caller.stage=="done" and last_caller.leader==1)
	var old_save:=Auction.fresh(0)
	old_save.flow=Auction.PREVIOUS_FLOW
	old_save=Auction.advance(Auction.advance(old_save,0,false),2,true)
	assert(old_save.queue==[1,0] and Auction.valid(old_save,0,"bidding",-1))
	var wallet:=MemoryWallet.new()
	wallet.cash_balance=12000
	wallet.persistence=false
	root.add_child(wallet)
	wallet.persistence=true
	var balance_before: int=wallet.cash_balance
	var model:=Model.new()
	model.wallet=wallet
	root.add_child(model)
	assert(model.start_round("2026111608"))
	await wait_ready(model)
	assert(not model.submit({"type":"bid","score":3}))
	assert(not model.submit({"type":"call_landlord","take":1}))
	wallet.fail_save=true
	assert(not model.submit({"type":"call_landlord","take":true}))
	assert(wallet.doudizhu_state.auction.choices.is_empty())
	wallet.fail_save=false
	var start: int=model.view.current_seat
	await choice(model,true)
	await choice(model,true)
	await choice(model,true)
	assert(model.view.current_seat==start and model.view.auction.returned)
	var saved: Dictionary=JSON.parse_string(JSON.stringify(wallet.doudizhu_state))
	assert(Model.valid_state(saved))
	var missing:=saved.duplicate(true)
	missing.erase("auction")
	assert(not Model.valid_state(missing))
	var tampered:=saved.duplicate(true)
	tampered.auction.rob_count=3
	assert(not Model.valid_state(tampered))
	await choice(model,false)
	assert(model.view.landlord==(start+1)%3 and model.in_doubling())
	var bottom:=Model.bottom_multiplier(model.view.bottom_cards,wallet.doudizhu_state)
	assert(Model.auction_product(wallet.doudizhu_state)==4 and model.effective_multiplier()==mini(16,4*bottom))
	assert(wallet.cash_balance==balance_before and Model.valid_state(wallet.doudizhu_state))
	while model.in_doubling(): assert(model.choose_double(4,model.doubling_seat()))
	assert(model.effective_multiplier()==16)
	var guard:=0
	while not model.can_leave() and guard<250:
		guard+=1
		assert(model.submit(model.suggested))
		await wait_ready(model)
	assert(model.can_leave() and Model.valid_state(JSON.parse_string(JSON.stringify(wallet.doudizhu_state))))
	var paid: int=wallet.cash_balance
	assert(model.settle() and wallet.cash_balance==paid)
	assert(model.discard_round())
	assert(model.start_round("2026111609"))
	await wait_ready(model)
	for i in 3: await choice(model,false)
	assert(model.view.phase=="redeal_pending")
	assert(model.submit({"type":"redeal"}))
	await wait_ready(model)
	assert(model.view.auction.stage=="call" and model.view.auction.choices.is_empty())
	assert(model.discard_round())
	model.queue_free()
	wallet.queue_free()
	await process_frame
	print("DOUDIZHU_AUCTION PASS terminal_paths=",terminal_paths," real_call_rob=true caller_final_response=true save_rollback=true json_tamper_rejected=true rob_multiplier=true cap16=true settlement_once=true all_pass_redeal=true")
	await check_uncapped_cash()
	quit()

func check_uncapped_cash() -> void:
	assert(Model.bottom_multiplier([0,4,8],{"scoring_v2":true})==5)
	assert(Model.bottom_multiplier([0,5,8],{"scoring_v2":true})==3)
	assert(Model.bottom_multiplier([0,1,2],{"scoring_v2":true})==4)
	assert(Model.bottom_multiplier([0,52,53],{"scoring_v2":true})==4)
	assert(Model.bottom_multiplier([0,2,52],{"scoring_v2":true})==2)
	assert(Model.bottom_multiplier([0,4,8],{})==1)
	assert(Model.capped_cash_deltas([-400,200,200],0,[3,0,0])==[-3,1,2])
	assert(Model.capped_cash_deltas([400,-200,-200],0,[1,3,12])==[15,-3,-12])
	var wallet:=MemoryWallet.new()
	wallet.persistence=false
	wallet.cash_balance=3
	wallet.doudizhu_cash_banks={"luo":13,"shen":9}
	root.add_child(wallet)
	var model:=Model.new()
	model.wallet=wallet
	root.add_child(model)
	assert(model.configure_difficulty("顶富","顶富"))
	assert(not model.start_round("2026111811"))
	wallet.cash_balance = 200
	assert(model.start_round("2026111811"))
	wallet.cash_balance = 3
	var seats: Array = wallet.doudizhu_state.npc_seats
	wallet.doudizhu_npc_accounts[seats[0]] = 13
	wallet.doudizhu_npc_accounts[seats[1]] = 9
	await wait_ready(model)
	if int(model.view.current_seat) == 0:
		await choice(model,false)
	await choice(model,true)
	while model.view.phase=="bidding": await choice(model,false)
	for seat in 3: assert(model.choose_double(4,seat))
	assert(model.effective_multiplier()>=64)
	var chip_balance:=wallet.balance
	var guard:=0
	while not model.can_leave() and guard<240:
		assert(model.submit(model.suggested))
		await wait_ready(model)
		guard+=1
	assert(model.can_leave())
	var receipt: Dictionary=wallet.doudizhu_state.host_settlement
	assert(int(receipt.base_stake)==200 and int(receipt.multiplier)>=64)
	assert(receipt.seat_deltas!=receipt.scheduled_deltas)
	assert(int(wallet.cash_balance)+int(wallet.doudizhu_npc_accounts[seats[0]])+int(wallet.doudizhu_npc_accounts[seats[1]])==25)
	assert(wallet.cash_balance>=0 and wallet.doudizhu_npc_accounts[seats[0]]>=0 and wallet.doudizhu_npc_accounts[seats[1]]>=0)
	assert(wallet.balance==chip_balance)
	var bankrupt: Array = wallet.doudizhu_state.bankrupt_npcs
	for seat in seats:
		assert((seat in bankrupt) == (int(wallet.doudizhu_npc_accounts[seat]) == 0))
	assert(not bankrupt.is_empty())
	var result_panel := preload("res://scripts/doudizhu_result.gd").new()
	root.add_child(result_panel)
	result_panel.update_result(wallet.doudizhu_state)
	for i in 2:
		assert(result_panel.seat_name(i + 1) == Model.Roster.nickname(seats[i]))
		assert(("破产" in result_panel.rows[i + 1].text) == (seats[i] in bankrupt))
	result_panel.queue_free()
	var account_fixture: Dictionary = wallet.doudizhu_npc_accounts.duplicate()
	account_fixture[seats[0]] = 0
	var random := RandomNumberGenerator.new()
	random.seed = 9004
	for i in 30:
		var next_pair := Model.Roster.draw(account_fixture, 3, random)
		assert(seats[0] not in next_pair and next_pair[0] != next_pair[1])
	print("NPC ROSTER PASS cap, bankruptcy receipt, zero-balance account excluded")
	var cash_after:=wallet.cash_balance
	assert(model.settle() and wallet.cash_balance==cash_after)
	var saved: Dictionary=JSON.parse_string(JSON.stringify(wallet.doudizhu_state))
	assert(Model.valid_state(saved))
	saved.host_settlement.seat_deltas[0]=9999
	assert(not Model.valid_state(saved))
	print("DOUDIZHU_TOP_CASH PASS base=200 multiplier=",receipt.multiplier," scheduled=",receipt.scheduled_deltas," paid=",receipt.seat_deltas)
	model.queue_free()
	wallet.queue_free()
	await process_frame
