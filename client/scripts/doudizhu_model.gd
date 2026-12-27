extends Node

const Roster = preload("res://scripts/doudizhu_npcs.gd")
var npc_rng := RandomNumberGenerator.new()

const WalletTiers = preload("res://scripts/table_tiers.gd")

signal changed
signal feedback(message: String)
signal action_applied(events: Array)
signal doubling_selected(seat: int, factor: int)

const Logic = preload("res://scripts/doudizhu/session.gd")
const AI = preload("res://scripts/doudizhu/ai.gd")
const Settlement = preload("res://scripts/doudizhu/settlement.gd")
const Cards = preload("res://scripts/doudizhu/cards.gd")
const Config = preload("res://scripts/doudizhu_config.gd")
const Auction = preload("res://scripts/doudizhu_auction.gd")
const ThinkTime = preload("res://scripts/doudizhu_think_time.gd")
var wallet: Node
var logic = Logic.new()
var view: Dictionary = {}
var suggested: Dictionary = {}
var automatic_suggested: Dictionary = {}
var automatic := false
# Pause autonomous retries only. A player may still retry a failed save manually.
var retry_wait := 0.0
var active := false
var paused := false
var busy := false
var remaining := Config.TURN_SECONDS
var npc_delay := 1.2
var next_play_delay := 1.2
var doubling_plans: Dictionary = {}
var long_pause_revision := -100
var save_failed := false
var worker: Thread
var last_net := 0
var rounds := 0
var visit_net := 0
var deal_difficulty: String = Config.DEAL_DIFFICULTY
var ai_difficulty: String = Config.AI_DIFFICULTY
var presentation_paused := false

func in_doubling() -> bool:
	return view.get("phase")=="playing" and wallet.doudizhu_state.has("doubling") and int(wallet.doudizhu_state.doubling.cursor)<3

func doubling_seat() -> int:
	var choices: Array=wallet.doudizhu_state.get("doubling",{}).get("choices",[])
	var landlord:=int(view.get("landlord",0))
	for offset in 3:
		var seat: int=(landlord-offset+3)%3
		if seat<choices.size() and int(choices[seat])==0: return seat
	return -1

func reset_clock_after_doubling() -> void:
	if not in_doubling():
		remaining=Config.TURN_SECONDS
		npc_delay=next_play_delay

func double_choice_pending(seat: int) -> bool:
	var choices: Array=wallet.doudizhu_state.get("doubling",{}).get("choices",[])
	return seat>=0 and seat<choices.size() and int(choices[seat])==0

static func double_product(state: Dictionary) -> int:
	var product:=1
	for factor in state.get("doubling",{}).get("choices",[]): product*=maxi(1,int(factor))
	return product

func effective_multiplier() -> int:
	return mini(int(wallet.doudizhu_state.get("snapshot",{}).get("multiplier_cap",Config.MULTIPLIER_CAP)),raw_multiplier())

func raw_multiplier() -> int:
	var state: Dictionary=wallet.doudizhu_state
	var core:=int(view.get("multiplier",1))
	if state.has("scoring_v2"):
		var factors: Dictionary=view.get("multiplier_breakdown",{})
		core=event_multiplier(factors)*spring_multiplier(factors)
	return core*double_product(state)*auction_product(state)*bottom_multiplier(view.get("bottom_cards",[]),state)

static func event_multiplier(factors: Dictionary) -> int:
	return 1 << clampi(int(factors.get("bombs",0))+int(factors.get("rocket",0)),0,27)

static func spring_multiplier(factors: Dictionary) -> int:
	return 2 if factors.get("spring",false) or factors.get("anti_spring",false) else 1

static func bottom_multiplier(cards: Array,state: Dictionary) -> int:
	if not state.has("scoring_v2") or cards.size()!=3: return 1
	var ranks: Array[int]=[]
	var jokers:=0
	for id in cards:
		var rank:=Cards.rank_of(int(id))
		if rank<3: return 1
		ranks.append(rank)
		if rank>=16: jokers+=1
	if jokers>0: return 4 if jokers==2 else 2
	ranks.sort()
	var flush:=Cards.suit_of(int(cards[0]))==Cards.suit_of(int(cards[1])) and Cards.suit_of(int(cards[0]))==Cards.suit_of(int(cards[2]))
	var straight:=ranks[2]<=14 and ranks[1]==ranks[0]+1 and ranks[2]==ranks[1]+1
	if flush and straight: return 5
	if ranks[0]==ranks[2]: return 4
	return 3 if flush or straight else 1

static func capped_cash_deltas(deltas: Array,landlord: int,balances: Array) -> Array:
	var paid: Array[int]=[0,0,0]
	var ceiling := 9007199254740991
	var first:=(landlord+2)%3
	var second:=(landlord+1)%3
	if int(deltas[landlord])>0:
		var capacity := ceiling - int(balances[landlord])
		for farmer in [first,second]:
			var amount := mini(capacity, mini(-int(deltas[farmer]),int(balances[farmer])))
			paid[farmer] = -amount
			capacity -= amount
		paid[landlord]=-paid[first]-paid[second]
	else:
		var loss:=mini(-int(deltas[landlord]),int(balances[landlord]))
		paid[first]=mini((loss+1)>>1, ceiling - int(balances[first]))
		paid[second]=mini(loss>>1, ceiling - int(balances[second]))
		paid[landlord]=-paid[first]-paid[second]
	return paid

static func auction_product(state: Dictionary) -> int:
	return 1<<int(state.get("auction",{}).get("rob_count",0))

static func resolved_settlement(snapshot: Dictionary,state: Dictionary) -> Dictionary:
	var candidate=Logic.new()
	if not candidate.restore(snapshot).ok: return {}
	var done: Dictionary=candidate.settlement()
	if not done.ok: return {}
	var raw: Dictionary=done.settlement
	var bottom:=bottom_multiplier(snapshot.get("bottom",[]),state)
	var effective:=mini(int(snapshot.multiplier_cap),int(raw.multiplier)*double_product(state)*auction_product(state)*bottom)
	var breakdown: Dictionary=raw.multiplier_breakdown.duplicate(true)
	breakdown["doubling_product"]=double_product(state)
	if state.has("auction"): breakdown["rob_product"]=auction_product(state)
	if state.has("scoring_v2"): breakdown["bottom_product"]=bottom
	var receipt:=Settlement.compute(raw.round_id,raw.winner_side,int(raw.landlord_seat),int(raw.base_stake),int(raw.bid_score),effective,breakdown)
	if state.has("settlement_balances"):
		receipt["scheduled_deltas"]=receipt.seat_deltas.duplicate()
		receipt.seat_deltas=capped_cash_deltas(receipt.seat_deltas,int(raw.landlord_seat),state.settlement_balances)
	return receipt

func choose_double(factor: int,seat: int = 0) -> bool:
	if busy or save_failed or presentation_paused or not in_doubling() or not double_choice_pending(seat) or factor not in [1,2,4]: return false
	var previous: Dictionary=wallet.doudizhu_state.duplicate(true)
	wallet.doudizhu_state.doubling.choices[seat]=factor
	wallet.doudizhu_state.doubling.cursor+=1
	if not _save():
		wallet.doudizhu_state=previous
		npc_delay=5.0
		remaining=5.0
		retry_wait=5.0
		feedback.emit("加倍选择保存失败，未生效，请重试")
		return false
	reset_clock_after_doubling()
	doubling_selected.emit(seat,factor)
	changed.emit()
	return true

func auto_double(delta: float) -> bool:
	if not in_doubling(): return false
	var selected: Array=[]
	var landlord:=int(view.get("landlord",0))
	for offset in 3:
		var seat: int=(landlord-offset+3)%3
		if not double_choice_pending(seat) or (seat==0 and not automatic): continue
		var plan: Dictionary=doubling_plans.get(seat,{})
		if plan.is_empty(): continue
		plan.delay=float(plan.delay)-delta
		if seat!=0 and float(plan.delay)>0.0: continue
		var factor:=int(plan.factor)
		selected.append({"seat":seat,"factor":factor})
	if selected.is_empty():
		return false
	var previous: Dictionary=wallet.doudizhu_state.duplicate(true)
	for choice in selected:
		wallet.doudizhu_state.doubling.choices[int(choice.seat)]=int(choice.factor)
		wallet.doudizhu_state.doubling.cursor+=1
	if not _save():
		wallet.doudizhu_state=previous
		npc_delay=5.0
		for choice in selected: doubling_plans[int(choice.seat)].delay=5.0
		remaining=5.0
		feedback.emit("加倍选择保存失败，未生效，请重试")
		return false
	npc_delay=-1.0
	for choice in selected: doubling_selected.emit(int(choice.seat),int(choice.factor))
	reset_clock_after_doubling()
	changed.emit()
	return true

func default_pending_doubles() -> bool:
	if not in_doubling(): return false
	var previous: Dictionary=wallet.doudizhu_state.duplicate(true)
	var selected: Array=[]
	var landlord:=int(view.get("landlord",0))
	for offset in 3:
		var seat: int=(landlord-offset+3)%3
		if not double_choice_pending(seat): continue
		wallet.doudizhu_state.doubling.choices[seat]=1
		wallet.doudizhu_state.doubling.cursor+=1
		selected.append(seat)
	if selected.is_empty(): return false
	if not _save():
		wallet.doudizhu_state=previous
		remaining=5.0
		npc_delay=5.0
		retry_wait=5.0
		feedback.emit("加倍选择保存失败，超时默认操作未生效")
		return false
	for seat in selected: doubling_selected.emit(seat,1)
	reset_clock_after_doubling()
	changed.emit()
	return true

const Cut = preload("res://scripts/doudizhu/cut.gd")
var mode := 0

func configure_difficulty(deal_tier: String, ai_tier: String, variant_index := 0) -> bool:
	var tiers:= ["新手","中级","老手","顶富"]
	if variant_index < 0 or variant_index >= Cut.IDS.size() or busy or not can_leave() or deal_tier not in tiers or ai_tier not in tiers:
		return false
	mode = variant_index
	deal_difficulty=deal_tier
	ai_difficulty=ai_tier
	return true

func _ready() -> void:
	npc_rng.randomize()
	if not wallet.doudizhu_state.is_empty():
		var restored: Dictionary = logic.restore(wallet.doudizhu_state.snapshot)
		if restored.ok:
			mode = maxi(0,Cut.IDS.find(wallet.doudizhu_state.snapshot.ruleset_id))
			deal_difficulty=str(wallet.doudizhu_state.snapshot.get("difficulty",Config.DEAL_DIFFICULTY))
			ai_difficulty=str(wallet.doudizhu_state.get("ai_difficulty",Config.AI_DIFFICULTY))
			_request_view()

static func valid_state(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not value.has_all(["status", "snapshot", "settlement_id"]) or value.status not in ["active", "settled"] or not value.snapshot is Dictionary or not value.settlement_id is String:
		return false
	if value.has("ai_difficulty") and value.ai_difficulty not in ["新手","中级","老手","顶富"]:
		return false
	if value.has("currency") and value.currency!="cash":
		return false
	if value.has("scoring_v2"):
		if value.scoring_v2!=true or value.get("currency")!="cash": return false
		var tier:=str(value.snapshot.get("difficulty",""))
		var stake := int(value.snapshot.get("base_stake", 0))
		var recovery := tier == "新手" and stake == Config.RECOVERY_STAKE
		if not Config.STAKES.has(tier) or (stake != int(Config.STAKES[tier]) and not recovery and not (tier == "顶富" and stake in Config.TOP_STAKES)): return false
		var cap: int = Config.RECOVERY_CAP if recovery else (Config.TOP_ENGINE_LIMIT if tier == "顶富" else Config.MULTIPLIER_CAP)
		if int(value.snapshot.get("multiplier_cap", 0)) != cap: return false
	var needs_balances: bool=value.has("scoring_v2") and value.status=="settled" and int(value.snapshot.get("multiplier_cap",0))==Config.TOP_ENGINE_LIMIT
	if needs_balances and not value.has("settlement_balances"): return false
	if value.has("settlement_balances"):
		if not value.has("scoring_v2") or value.status != "settled": return false
		var balances: Variant=value.settlement_balances
		if not balances is Array or balances.size()!=3: return false
		for amount in balances:
			if not (amount is int or amount is float) or float(amount)!=float(int(amount)) or int(amount)<0: return false
	var candidate = Logic.new()
	if not candidate.restore(value.snapshot).ok:
		return false
	if value.snapshot.get("ruleset_id") in Cut.IDS and not value.has("auction"): return false
	if value.has("auction"):
		if not Auction.valid(value.auction,int(value.snapshot.starting_bidder),str(value.snapshot.phase),int(value.snapshot.landlord)): return false
		if value.snapshot.phase=="bidding" and int(value.snapshot.bid_count)!=0: return false
		if value.snapshot.phase in ["playing","finished"] and int(value.snapshot.bid_current)!=1: return false
	if value.has("doubling"):
		var d: Variant=value.doubling
		if not d is Dictionary or not d.get("choices") is Array or d.choices.size()!=3 or not (d.get("cursor") is int or d.get("cursor") is float): return false
		if float(d.cursor)!=float(int(d.cursor)) or int(d.cursor)<0 or int(d.cursor)>3: return false
		var count:=0
		for factor in d.choices:
			if not (factor is int or factor is float) or float(factor)!=float(int(factor)) or int(factor) not in [0,1,2,4]: return false
			if int(factor)>0: count+=1
		if count!=int(d.cursor): return false
		if int(value.snapshot.get("landlord",-1))<0 and int(d.cursor)!=0: return false
		if value.snapshot.get("plays_count",[]).any(func(n): return int(n)>0) and int(d.cursor)!=3: return false
		if value.snapshot.phase=="finished" and int(d.cursor)!=3: return false
		if value.status=="settled" and not value.has("host_settlement"): return false
	if value.status=="active" and value.has("host_settlement"): return false
	var seats: Variant = value.get("npc_seats", Roster.LEGACY)
	if not seats is Array or seats.size() != 2 or seats[0] == seats[1]:
		return false
	if value.has("npc_seats"):
		for key in seats:
			if not Roster.valid_key(key):
				return false
		if Roster.avatar(seats[0]) == Roster.avatar(seats[1]):
			return false
	var bankrupt: Variant = value.get("bankrupt_npcs", [])
	if not bankrupt is Array or (value.status != "settled" and not bankrupt.is_empty()):
		return false
	for key in bankrupt:
		if key not in seats:
			return false
	# JSON loads integral amounts as floats; compare both receipts in the same JSON representation.
	if value.has("host_settlement") and JSON.parse_string(JSON.stringify(value.host_settlement))!=JSON.parse_string(JSON.stringify(resolved_settlement(value.snapshot,value))): return false
	var done: Dictionary = candidate.settlement()
	return (value.status == "active" and value.settlement_id == "") or (value.status == "settled" and done.ok and value.settlement_id == done.settlement.settlement_id)

func has_round() -> bool:
	return not wallet.doudizhu_state.is_empty()

func uses_cash() -> bool:
	return not has_round() or can_leave() or wallet.doudizhu_state.get("currency","chips")=="cash"

func table_balance() -> int:
	return int(wallet.cash_balance if uses_cash() else wallet.balance)

func npc_avatar(index: int) -> int:
	return Roster.avatar(Roster.seat_key(wallet.doudizhu_state, index))

func npc_name(index: int) -> String:
	return Roster.nickname(Roster.seat_key(wallet.doudizhu_state, index))

func can_leave() -> bool:
	return not has_round() or wallet.doudizhu_state.status == "settled"

func discard_round() -> bool:
	var was_active := active
	active=false
	if worker!=null and worker.is_started():
		worker.wait_to_finish()
		worker=null
	busy=false
	var previous: Dictionary=wallet.doudizhu_state.duplicate(true)
	wallet.doudizhu_state={}
	if not _save():
		wallet.doudizhu_state=previous
		active=was_active
		if not previous.is_empty(): _request_view()
		feedback.emit("未能保存离桌状态，请重试")
		return false
	logic=Logic.new()
	view={}
	suggested={}
	automatic_suggested={}
	automatic=false
	doubling_plans.clear()
	retry_wait=0.0
	long_pause_revision=-100
	paused=false
	presentation_paused=false
	save_failed=false
	remaining=Config.TURN_SECONDS
	changed.emit()
	return true

var top_stake := 200

func start_round(seed_text: String = "", use_magnet: bool = false) -> bool:
	if busy or presentation_paused or not can_leave():
		return false
	if not wallet.tier_unlocked(WalletTiers.NAMES.find(deal_difficulty)):
		feedback.emit("当前身份无法在此场次开始新局")
		return false
	if use_magnet and wallet.magnet_stock() <= 0:
		feedback.emit("王炸磁铁库存不足")
		return false
	var stake := Config.regular_stake(deal_difficulty, wallet.cash_balance)
	var top:=deal_difficulty=="顶富"
	if top and top_stake in Config.TOP_STAKES:
		stake = top_stake
	var cap: int = Config.TOP_ENGINE_LIMIT if top else (Config.RECOVERY_CAP if stake == Config.RECOVERY_STAKE else Config.MULTIPLIER_CAP)
	var minimum:=Config.top_minimum(stake) if top else 2*stake*cap
	if wallet.cash_balance < minimum:
		feedback.emit("开局需至少 %s 元现金" % minimum)
		return false
	var previous = logic
	logic = Logic.new()
	var seed_value := seed_text
	if seed_value.is_empty():
		var entropy := Crypto.new().generate_random_bytes(8)
		if entropy.size() != 8:
			logic = previous
			feedback.emit("洗牌初始化失败，请重试")
			return false
		seed_value = str(entropy.decode_s64(0) & 0x7fffffffffffffff)
	var pack := []
	if mode != 0 and wallet.doudizhu_state.get("status") == "settled":
		var last: Dictionary = wallet.doudizhu_state.snapshot
		if last.ruleset_id == Cut.IDS[mode]: pack = Cut.collected(last)
	var created: Dictionary = logic.create({"round_id": "ddz-%s-%s" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()], "ruleset_id": Cut.IDS[mode], "previous_pack":pack, "seed": seed_value, "starting_bidder": -1, "joker_magnet": use_magnet, "base_stake": stake, "multiplier_cap": cap, "difficulty": deal_difficulty})
	if not created.ok:
		logic = previous
		return false
	var old_state: Dictionary = wallet.doudizhu_state.duplicate(true)
	wallet.doudizhu_state = {"status": "active", "snapshot": logic.export_snapshot().snapshot, "settlement_id": "", "ai_difficulty": ai_difficulty,"doubling":{"cursor":0,"choices":[0,0,0]}}
	wallet.doudizhu_state.auction=Auction.fresh(int(wallet.doudizhu_state.snapshot.starting_bidder))
	wallet.doudizhu_state["currency"]="cash"
	wallet.doudizhu_state["scoring_v2"]=true
	var old_accounts: Dictionary = wallet.doudizhu_npc_accounts.duplicate()
	wallet.doudizhu_state["npc_seats"] = Roster.draw(wallet.doudizhu_npc_accounts, WalletTiers.NAMES.find(deal_difficulty), npc_rng, stake * 64 if top else 0)
	var magnet_tier: int = wallet.identity_profile.current
	var magnets_before: int = wallet.magnet_stock()
	if use_magnet:
		wallet.shop_inventory.magnets[magnet_tier] -= 1
	if not _save():
		wallet.shop_inventory.magnets[magnet_tier] = magnets_before
		wallet.doudizhu_npc_accounts = old_accounts
		logic = previous
		wallet.doudizhu_state = old_state
		feedback.emit("保存失败，牌局未开始，请重试")
		return false
	automatic = false
	long_pause_revision=-100
	save_failed = false
	view={}
	_request_view()
	return true

func _save() -> bool:
	return preload("res://scripts/wallet_transaction.gd").persist(wallet)

func submit(action: Dictionary) -> bool:
	if in_doubling() or presentation_paused: return false
	if busy or save_failed or view.is_empty() or view.get("phase") not in ["bidding", "playing", "redeal_pending"]:
		return false
	# Validate host input before the upstream dedup fingerprint can coerce field types.
	if not action.get("type") is String:
		return false
	if view.get("phase")=="bidding" and wallet.doudizhu_state.has("auction"):
		return submit_auction(action)
	if action.type == "bid" and not action.get("score") is int:
		return false
	if action.type == "play":
		if not action.get("cards") is Array or not action.get("main_rank") is int or not action.get("pattern") is String:
			return false
		for id in action.cards:
			if not id is int: return false
	var old_state: Dictionary = wallet.doudizhu_state.duplicate(true)
	var command := action.duplicate(true)
	command.command_id = "%s-%s" % [view.round_id, int(view.revision) + 1]
	command.expected_revision = int(wallet.doudizhu_state.snapshot.revision)
	command.seat = -1 if action.get("type") == "redeal" else int(view.current_seat)
	var result: Dictionary = logic.dispatch(command)
	if not result.ok:
		feedback.emit(str(result.error.message))
		return false
	wallet.doudizhu_state.snapshot = logic.export_snapshot().snapshot
	if action.type=="redeal" and wallet.doudizhu_state.has("auction"):
		wallet.doudizhu_state.auction=Auction.fresh(int(wallet.doudizhu_state.snapshot.starting_bidder))
	if not _save():
		wallet.doudizhu_state = old_state
		logic.restore(old_state.snapshot)
		npc_delay = 5.0
		remaining = 5.0
		retry_wait=5.0
		feedback.emit("保存失败，本次动作已撤回，请重试")
		return false
	_request_view()
	action_applied.emit(result.events)
	return true

func submit_auction(action: Dictionary) -> bool:
	var previous: Dictionary=wallet.doudizhu_state.duplicate(true)
	var auction: Dictionary=previous.auction
	var kind: String="call_landlord" if auction.stage=="call" else "rob_landlord"
	if action.get("type")!=kind or not action.get("take") is bool: return false
	var seat:=Auction.current(auction)
	var next:=Auction.advance(auction,seat,action.take)
	if next.is_empty(): return false
	var events: Array=[{"type":"landlord_bid","seq":next.choices.size(),"payload":{"seat":seat,"stage":auction.stage,"take":action.take,"final_response":auction.returned,"ends_auction":next.stage in ["done","redeal"]}}]
	if next.stage in ["done","redeal"]:
		# Resolve ownership through the core's public, validated bidding API at base x1.
		for i in 3:
			var current_view: Dictionary=logic.observe(0)
			var actor:=int(current_view.current_seat)
			var result: Dictionary=logic.dispatch({"type":"bid","score":1 if next.stage=="done" and actor==int(next.leader) else 0,"seat":actor,"expected_revision":int(current_view.revision),"command_id":"auction-resolve-%s-%s"%[current_view.round_id,current_view.revision]})
			if not result.ok:
				logic.restore(previous.snapshot)
				return false
			for event in result.events:
				if event.type!="bid_placed": events.append(event)
	wallet.doudizhu_state.auction=next
	wallet.doudizhu_state.snapshot=logic.export_snapshot().snapshot
	if not _save():
		wallet.doudizhu_state=previous
		logic.restore(previous.snapshot)
		retry_wait=5.0
		feedback.emit("叫抢选择保存失败，未生效，请重试")
		return false
	_request_view()
	action_applied.emit(events)
	return true

func _request_view() -> void:
	retry_wait=0.0
	busy = true
	suggested = {}
	automatic_suggested={}
	remaining = Config.TURN_SECONDS
	# A private snapshot and a worker-owned Session keep the scene tree and live state off the worker.
	var saved: Dictionary = logic.export_snapshot().snapshot
	worker = Thread.new()
	var auction: Dictionary=wallet.doudizhu_state.get("auction",{}).duplicate(true)
	var pending_doubles: Dictionary=wallet.doudizhu_state.get("doubling",{}).duplicate(true)
	var can_pause_long:=int(saved.revision)-long_pause_revision>=9
	var scoring: bool=wallet.doudizhu_state.has("scoring_v2")
	# Capture immutable identities on the main thread. Never send wallet or scene objects.
	var identities:=[-1-int(wallet.get("selected_character")),npc_avatar(0),npc_avatar(1)]
	var error := worker.start(_compute.bind(saved,ai_difficulty,auction,automatic,pending_doubles,can_pause_long,scoring,identities))
	if error != OK:
		worker = null
		_accept_view(_compute(saved,ai_difficulty,auction,automatic,pending_doubles,can_pause_long,scoring,identities))
	changed.emit()

static func _compute(saved: Dictionary, ai_tier: String = Config.AI_DIFFICULTY, auction: Dictionary = {}, host_automatic: bool = false, doubles: Dictionary = {}, allow_long: bool = false, scoring: bool = false, identities: Array = [0,0,0]) -> Dictionary:
	var local = Logic.new()
	var restored: Dictionary = local.restore(saved)
	if not restored.ok:
		return {"error": "牌局恢复失败"}
	var public: Dictionary = local.observe(0)
	var decision: Dictionary = {}
	var automatic_decision: Dictionary={}
	var delay:=1.2
	var plans: Dictionary={}
	if public.phase in ["bidding", "playing"]:
		var in_auction: bool=public.phase=="bidding" and not auction.is_empty()
		var seat := Auction.current(auction) if in_auction else int(public.current_seat)
		var actor: Dictionary = public if seat == 0 else local.observe(seat)
		if in_auction:
			# Auction is host-owned until its call/rob sequence resolves into core bids.
			# Give AI the actual queued seat; core.current_seat still names the original bidder.
			actor.current_seat=seat
			actor.revision=int(saved.revision)+auction.choices.size()
			actor.rob_count=int(auction.get("rob_count",0))
			if auction.stage=="rob": actor.bids=[1,0,0]
		var seed:="%s:%s:%s"%[public.round_id,actor.revision,seat]
		decision = AI.new(0 if seat==0 else identities[seat]).choose_action(actor, {"difficulty":ai_tier,"seed":seed})
		if seat==0:
			automatic_decision=AI.new(identities[seat]).choose_action(actor,{"difficulty":host_tier_below(ai_tier),"seed":seed})
		else:
			delay=ThinkTime.estimate("auction" if public.phase=="bidding" else "play",ai_tier,actor,decision,allow_long,identities[seat])
		if in_auction:
			decision.action={"type":"call_landlord" if auction.stage=="call" else "rob_landlord","take":int(decision.get("action",{}).get("score",0))>0}
			if seat==0:
				automatic_decision.action={"type":decision.action.type,"take":int(automatic_decision.get("action",{}).get("score",0))>0}
			public.current_seat=seat
			public.auction=auction.duplicate(true)
			public.legal_actions=Auction.actions(auction) if seat==0 else []
	if public.phase=="playing" and not doubles.is_empty() and int(doubles.get("cursor",3))<3:
		var cap:=int(saved.multiplier_cap)
		var bottom:=bottom_multiplier(public.get("bottom_cards",[]),{"scoring_v2":true}) if scoring else 1
		var risk:=mini(cap,int(public.get("multiplier",1))*auction_product({"auction":auction})*double_product({"doubling":doubles})*bottom)
		for actor_seat in 3:
			if int(doubles.choices[actor_seat])!=0: continue
			var observed: Dictionary=public if actor_seat==0 else local.observe(actor_seat)
			var tier:=host_tier_below(ai_tier) if actor_seat==0 else ai_tier
			var ai:=AI.new(identities[actor_seat])
			var factor:=ai.choose_doubling(observed,tier,risk,cap)
			var uncertainty:=1.0-float(absi(ai._bid_strength(observed.hand)-14))/14.0
			plans[actor_seat]={"factor":factor,"delay":ThinkTime.estimate("double",tier,observed,{"uncertainty":uncertainty},false,identities[actor_seat])}
	if not auction.is_empty():
		public.revision=int(saved.revision)+auction.choices.size()-(3 if auction.stage in ["done","redeal"] else 0)
	return {"round_id":saved.round_id,"core_revision":saved.revision,"auction_count":auction.get("choices",[]).size(),
		"view": public,"decision":automatic_decision if host_automatic and not automatic_decision.is_empty() else decision,
		"manual_decision":decision,"automatic_decision":automatic_decision,"delay":delay,"doubling_plans":plans}

static func host_tier_below(tier: String) -> String:
	match tier:
		"中级": return "新手"
		"老手": return "中级"
		"顶富": return "老手"
		_: return "新手"

func _accept_view(result: Dictionary) -> void:
	busy = false
	if result.has("error"):
		feedback.emit(result.error)
		return
	var state: Dictionary=wallet.doudizhu_state
	var snapshot: Dictionary=state.get("snapshot",{})
	if snapshot.get("round_id")!=result.round_id or snapshot.get("revision")!=result.core_revision or state.get("auction",{}).get("choices",[]).size()!=result.auction_count:
		suggested={}
		automatic_suggested={}
		doubling_plans.clear()
		view={}
		if not snapshot.is_empty() and logic.restore(snapshot).ok:
			_request_view()
		return
	view = result.view
	suggested = result.get("manual_decision",result.decision).get("action", {}).duplicate(true)
	automatic_suggested=result.get("automatic_decision",{}).get("action",{}).duplicate(true)
	next_play_delay=float(result.get("delay",1.2))
	npc_delay=next_play_delay
	doubling_plans=result.get("doubling_plans",{})
	if npc_delay>5.0: long_pause_revision=int(view.revision)
	remaining = Config.TURN_SECONDS
	if view.phase == "finished":
		settle()
	changed.emit()

func _process(delta: float) -> void:
	if paused or presentation_paused:
		return
	if worker != null and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		worker = null
		_accept_view(result)
	if not active or busy or presentation_paused or save_failed or view.is_empty() or wallet.doudizhu_state.get("status") == "settled":
		return
	if retry_wait>0.0:
		retry_wait=maxf(0.0,retry_wait-delta)
		return
	if in_doubling():
		remaining=maxf(0,remaining-delta)
		auto_double(delta)
		if remaining<=0: default_pending_doubles()
		return
	if view.phase == "redeal_pending":
		npc_delay -= delta
		if npc_delay <= 0: submit({"type": "redeal"})
	elif view.phase in ["bidding", "playing"]:
		remaining = maxf(0.0, remaining - delta)
		if int(view.current_seat)==0 and automatic:
			if not automatic_suggested.is_empty(): submit(automatic_suggested)
		elif int(view.current_seat) != 0:
			npc_delay -= delta
			if npc_delay <= 0 and not suggested.is_empty(): submit(suggested)
		elif remaining <= 0 and not suggested.is_empty():
			submit(suggested)

func settle() -> bool:
	if wallet.doudizhu_state.get("status") == "settled":
		return true
	var finished: Dictionary = logic.settlement()
	if not finished.ok:
		return false
	var cash_round: bool=wallet.doudizhu_state.get("currency","chips")=="cash"
	var balance_key:= "cash_balance" if cash_round else "balance"
	var dynamic_npcs: bool = wallet.doudizhu_state.has("npc_seats")
	var bank_key := "doudizhu_npc_accounts" if dynamic_npcs else ("doudizhu_cash_banks" if cash_round else "npc_banks")
	var npc_ids: Array = wallet.doudizhu_state.get("npc_seats", Config.NPC_IDS)
	var unit:= "现金" if cash_round else "筹码"
	var old_balance:=int(wallet.get(balance_key))
	var banks: Dictionary=wallet.get(bank_key)
	var old_banks:=banks.duplicate(true)
	var old_profile: Dictionary = wallet.player_profile.duplicate(true)
	var old_state: Dictionary = wallet.doudizhu_state.duplicate(true)
	var settlement_state:=old_state.duplicate()
	var close_to_ceiling := maxi(old_balance, maxi(int(banks[npc_ids[0]]), int(banks[npc_ids[1]]))) > 9007199254737791
	if old_state.has("scoring_v2") and (int(old_state.snapshot.multiplier_cap) == Config.TOP_ENGINE_LIMIT or close_to_ceiling):
		settlement_state["settlement_balances"]=[old_balance,int(banks[npc_ids[0]]),int(banks[npc_ids[1]])]
	var result:=resolved_settlement(old_state.snapshot,settlement_state)
	if result.is_empty() or not result.has("seat_deltas"):
		save_failed = true
		feedback.emit("牌局结算校验失败，已保留原始数据")
		return false
	var deltas: Array = result.seat_deltas
	if old_balance + int(deltas[0]) < 0:
		feedback.emit(unit+"风险校验失败，已保留牌局，请勿重复开局")
		save_failed = true
		return false
	for i in 2:
		if int(old_banks[npc_ids[i]]) + int(deltas[i+1]) < 0:
			save_failed = true
			feedback.emit("对手"+unit+"校验失败，已保留牌局")
			return false
	wallet.set(balance_key,old_balance+int(deltas[0]))
	var bankrupt: Array[String] = []
	for i in 2:
		var npc_id: String = npc_ids[i]
		banks[npc_id] = int(banks[npc_id]) + int(deltas[i+1])
		if int(old_banks[npc_id]) > 0 and int(banks[npc_id]) == 0:
			bankrupt.append(npc_id)
	wallet.doudizhu_state["bankrupt_npcs"] = bankrupt
	var history: Array = wallet.doudizhu_state.snapshot.get("history", [])
	var counter_bomb := false
	var player_patterns := {}
	var target: Dictionary = {}
	var passes := 0
	for action in history:
		if action.move.type == "pass":
			passes += 1
			if passes == 2:
				target = {}
			continue
		if action.move.type != "play":
			continue
		if int(action.seat) == 0:
			player_patterns[str(action.move.get("pattern", ""))] = true
		if int(action.seat) == 0 and action.move.get("pattern", "") in ["bomb", "rocket"] and not target.is_empty():
			if int(target.seat) == int(result.landlord_seat) and target.move.get("pattern", "") == "bomb":
				counter_bomb = true
		target = action
		passes = 0
	var last: Dictionary = history.back() if not history.is_empty() else {}
	var move: Dictionary = last.get("move", {})
	wallet.Profile.record_doudizhu(wallet.player_profile, {"round_id": result.round_id, "role": "landlord" if int(result.landlord_seat) == 0 else "farmer", "winner_side": result.winner_side, "net": int(deltas[0]), "base_stake": int(result.base_stake), "effective_multiplier": int(result.multiplier), "bomb_count": int(wallet.doudizhu_state.snapshot.bomb_count), "spring": bool(wallet.doudizhu_state.snapshot.spring), "anti_spring": bool(wallet.doudizhu_state.snapshot.anti_spring), "last_kind": move.get("pattern", ""), "last_size": move.get("cards", []).size(), "last_seat": last.get("seat", -1), "bankrupt": not bankrupt.is_empty(), "counter_bomb": counter_bomb, "player_straight": player_patterns.has("straight"), "player_explosive": player_patterns.has("bomb") or player_patterns.has("rocket"), "no_single_finish": not player_patterns.has("single"), "straight_and_plane": player_patterns.has("straight") and (player_patterns.has("airplane_single") or player_patterns.has("airplane_pair") or player_patterns.has("triple_chain"))})
	wallet.doudizhu_state.status = "settled"
	wallet.doudizhu_state.settlement_id = result.settlement_id
	wallet.doudizhu_state.host_settlement=result.duplicate(true)
	if settlement_state.has("settlement_balances"):
		wallet.doudizhu_state["settlement_balances"]=settlement_state.settlement_balances
	var pending_count: int = wallet.pending_activity_events.size()
	var facts := ["role:landlord" if int(result.landlord_seat) == 0 else "role:farmer"]
	if cash_round and int(deltas[0]) > 0:
		facts.append("cash_win")
	var exposure := int(result.base_stake) * mini(int(result.multiplier), 16)
	wallet.queue_activity_settlement("doudizhu", str(result.round_id), facts, WalletTiers.NAMES.find(str(old_state.snapshot.get("difficulty", ""))), mini(old_balance, exposure) if cash_round else 0, int(result.base_stake))
	if not _save():
		wallet.pending_activity_events.resize(pending_count)
		wallet.set(balance_key,old_balance)
		wallet.set(bank_key,old_banks)
		wallet.player_profile = old_profile
		wallet.doudizhu_state = old_state
		save_failed = true
		feedback.emit("结算保存失败，"+unit+"已回退，请重试结算")
		return false
	save_failed = false
	last_net = int(deltas[0])
	visit_net += last_net
	rounds += 1
	wallet.changed.emit()
	return true

func _exit_tree() -> void:
	if worker != null and worker.is_started():
		worker.wait_to_finish()
