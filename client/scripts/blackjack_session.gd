extends "res://scripts/player_account.gd"

signal clock_changed
signal cue(kind: String)
signal dealer_voice(kind: String)
signal double_applied(super_double: bool)
const Tables := preload("res://scripts/table_tiers.gd")
var table_tier := -1
const MIN_BET := 100
const DEFAULT_BET := 200
const DENOMINATIONS := [100, 500, 1000]
const NPC_IDS := ["luo", "shen"]
const NPC_START := {"luo": 30000, "shen": 24000}
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS := ["♠", "♥", "♦", "♣"]
var seat_started_at := 0.0
var seat_ledger: Array = []
var bet := DEFAULT_BET
var draft: Array = []
var phase := "observing"
var player: Dictionary = {}
var dealer: Dictionary = {}
var npcs: Array = []
var shoe: Array = []
var npc_banks := NPC_START.duplicate()
var streaks := {"luo": {"wins": 0, "losses": 0}, "shen": {"wins": 0, "losses": 0}}
var seated := false
var auto_paused := true
var at_table := false
var next_at := 0.0
var action_deadline := 0.0
var deal_pass := 0
var reveal_index := 0
var dealer_visible := false
var pending_result: Dictionary = {}
var recovery_date := ""
var completed_rounds := 0
var rng := RandomNumberGenerator.new()
var npc_bet_rng := RandomNumberGenerator.new()
var now := 0.0
var last_frame_usec := -1

func _ready() -> void:
	prepare_storage()
	rng.randomize()
	npc_bet_rng.randomize()
	now = Time.get_unix_time_from_system() if now == 0 else now
	var has_save := FileAccess.file_exists(storage_path) or FileAccess.file_exists(storage_path + ".bak")
	var loaded := persistence and load_state()
	save_blocked = persistence and has_save and not loaded
	if persistence and not has_save:
		cash_balance = 800
	if persistence and not save_blocked:
		Gifts.recover(self)
	at_table = false
	seated = false
	auto_paused = true
	next_at = 0
	action_deadline = 0
	if not loaded or (player.is_empty() and phase != "betting"):
		open_betting()
	elif phase not in ["betting", "dealing", "acting", "npc-acting", "dealer", "revealing", "result"]:
		open_betting()

func _process(_delta: float) -> void:
	if not persistence:
		return
	advance_clock(Time.get_unix_time_from_system(), Time.get_ticks_usec())

# Keep save timestamps in wall time, but consume an animation delay in elapsed time.
func advance_clock(wall_time: float, ticks_usec: int) -> void:
	if last_frame_usec >= 0 and at_table and next_at > 0:
		var elapsed := maxf(0.0, float(ticks_usec - last_frame_usec) / 1000000.0)
		next_at = wall_time + maxf(0.0, next_at - now - elapsed)
	last_frame_usec = ticks_usec
	tick(wall_time)

static func total(hand: Array) -> Dictionary:
	var points := 0
	var aces := 0
	for card in hand:
		var rank: String = card["rank"]
		if rank == "A":
			points += 11
			aces += 1
		elif rank in ["J", "Q", "K"]:
			points += 10
		else:
			points += rank.to_int()
	while points > 21 and aces > 0:
		points -= 10
		aces -= 1
	return {"points": points, "soft": aces > 0}

static func outcome(hand: Array, house: Array, stake: int) -> Dictionary:
	var p: int = total(hand).points
	var d: int = total(house).points
	var natural := hand.size() == 2 and p == 21
	var house_natural := house.size() == 2 and d == 21
	if p > 21:
		return {"result": "输", "returned": 0}
	if house_natural:
		return {"result": "和" if natural else "输", "returned": stake if natural else 0}
	if natural:
		return {"result": "Blackjack", "returned": int(round(stake * 2.5))}
	if d > 21 or p > d:
		return {"result": "赢", "returned": stake * 2}
	if p == d:
		return {"result": "和", "returned": stake}
	return {"result": "输", "returned": 0}

func new_hand(stake: int = 0, id: String = "") -> Dictionary:
	return {"cards": [], "stood": false, "result": "", "stake": stake, "next_action": 0.0, "id": id, "revealed": false}

const PACK_SIZE := 312
var advancing := false

func shuffled_shoe() -> Array:
	var pack: Array = []
	for deck in 6:
		for suit in SUITS:
			for rank in RANKS:
				pack.append({"rank": rank, "suit": suit, "uid": int(dealer.get("packs", 0))*PACK_SIZE + pack.size()})
	for i in range(pack.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var card = pack[i]
		pack[i] = pack[j]
		pack[j] = card
	return pack

func draw_card() -> Dictionary:
	if shoe.size() < 12:
		shoe.append_array(shuffled_shoe())
		if dealer.has("packs"):
			dealer.packs += 1
	return shoe.pop_back()

func enter_table() -> void:
	if not at_table and (seat_started_at <= 0 or phase in ["betting", "result"]):
		seat_started_at = now
		seat_ledger.clear()
	if not player.is_empty() and phase in ["dealing", "acting", "npc-acting", "dealer"]:
		record_seat_bet(int(player.stake), 0.0)
	at_table = true
	seated = true
	auto_paused = true
	action_deadline = 0
	if player.is_empty() and (phase != "betting" or npcs.size() != NPC_IDS.size()):
		open_betting()
	elif phase == "acting" and player.stood:
		start_npcs()
	elif phase == "acting" and total(player.cards).points >= 21:
		player.stood = true
		start_npcs()
	elif phase in ["dealing", "npc-acting", "dealer", "revealing"]:
		next_at = now + 0.7
	notify()

func leave_table() -> void:
	at_table = false
	seated = false
	auto_paused = true
	next_at = 0
	action_deadline = 0
	if phase == "betting":
		draft.clear()
	notify()

func reserve_seat() -> void:
	enter_table()

func open_betting() -> void:
	phase = "betting"
	shoe = []
	next_at = 0
	player = {}
	dealer = new_hand()
	npcs.clear()
	for id in NPC_IDS:
		npcs.append(new_hand(choose_npc_stake(id), id))
	dealer_visible = false
	reveal_index = 0
	deal_pass = 0
	action_deadline = 0
	auto_paused = true
	recovery_message = ""
	prepare_draft()
	notify()

func next_round() -> void:
	if phase != "result" or not at_table:
		return
	pending_result.clear()
	open_betting()
	dealer_voice.emit("bet")

func prepare_draft() -> void:
	draft.clear()
	# A previous confirmed bet is history, never an unconfirmed draft.

static func public_card_index(values: Array) -> int:
	if values.size() < 2:
		return -1
	return 1 if card_points(values[1]) > card_points(values[0]) else 0

static func card_points(value: Dictionary) -> int:
	var rank: String = value.get("rank", "")
	return 11 if rank == "A" else (10 if rank in ["J", "Q", "K"] else rank.to_int())

func house_revealed() -> bool:
	return phase in ["revealing", "result"] and dealer_visible

func draft_total() -> int:
	var result := 0
	for value in draft:
		result += int(value)
	return result

func seat_net() -> int:
	var net := 0
	for entry in seat_ledger:
		if entry.status == "settled":
			net += int(entry.net)
	return net

func seat_rounds() -> int:
	var count := 0
	for entry in seat_ledger:
		if entry.status == "settled":
			count += 1
	return count

func record_seat_bet(stake: int, timestamp: float) -> void:
	var round_id := completed_rounds + 1
	for entry in seat_ledger:
		if int(entry.round) == round_id:
			return
	seat_ledger.append({"round": round_id, "started_at": timestamp, "settled_at": 0.0, "stake": stake, "returned": 0, "net": 0, "status": "pending", "result": ""})

func record_seat_result(returned: int, result: String) -> void:
	record_seat_bet(int(player.stake), 0.0)
	for entry in seat_ledger:
		if int(entry.round) == completed_rounds + 1 and entry.status == "pending":
			entry.returned = returned
			entry.net = returned - int(entry.stake)
			entry.result = result
			entry.status = "settled"
			entry.settled_at = now
			return

func select_table_tier(tier: int) -> bool:
	if tier not in [0,1,2,3] or phase not in ["betting","result","seat-window"]:
		return false
	if not tier_unlocked(tier):
		return false
	# A restart can restore an uncommitted all-in or chip selection.
	# Explicit leave_table() already clears drafts, as does changing tiers.
	if tier == table_tier and phase == "betting" and not draft.is_empty() and npcs.size() == NPC_IDS.size():
		return true
	table_tier=tier
	open_betting()
	return true

func bet_limit() -> int:
	return Tables.maximum("blackjack",table_tier)

func valid_opening_stake(amount: int) -> bool:
	return amount>0 and amount<=balance and amount<=bet_limit() and (amount==balance and table_tier<0 or (amount>=Tables.minimum("blackjack",table_tier) and (amount==balance or amount%100==0)))

func add_chip(value: int) -> void:
	if phase != "betting" or value not in Tables.denominations(table_tier):
		return
	if draft_total() + value > bet_limit():
		feedback.emit("已达本桌投注上限")
		return
	if draft_total() + value > balance:
		feedback.emit("可用筹码不足")
		return
	draft.append(value)
	cue.emit("chip")
	notify()

func can_all_in() -> bool:
	return phase == "betting" and valid_opening_stake(mini(balance, bet_limit()))

func all_in() -> void:
	if not can_all_in():
		return
	# One reversible selection, including any remainder earned from a shared pool.
	draft.assign([mini(balance,bet_limit())])
	cue.emit("chip")
	notify()

func can_confirm_bet() -> bool:
	var amount := draft_total()
	return phase == "betting" and tier_unlocked(table_tier) and valid_opening_stake(amount)

func undo_chip() -> void:
	if phase == "betting" and not draft.is_empty():
		draft.pop_back()
		notify()

func clear_chips() -> void:
	if phase == "betting":
		draft.clear()
		notify()

func cancel_bet() -> void:
	if phase != "betting":
		return
	draft.clear()
	notify()

func confirm_bet() -> bool:
	if phase != "betting":
		return false
	if not tier_unlocked(table_tier):
		feedback.emit("当前身份无法在此场次开始新局")
		return false
	var amount := draft_total()
	if not can_confirm_bet():
		feedback.emit("本桌最低下注 %s 筹码；也可使用可用的全押选项" % Tables.minimum("blackjack", table_tier))
		return false
	if not begin_round(true, amount):
		return false
	dealer_voice.emit("deal")
	if balance == 0:
		feedback.emit("已押上全部筹码，当前可用筹码为0")
	return true

func chip_recovery_available() -> bool:
	var today := Time.get_date_string_from_unix_time(int(now + 8 * 3600))
	return balance < MIN_BET and recovery_date != today

func claim_recovery() -> void:
	var today: String = Time.get_date_string_from_unix_time(int(now + 8 * 3600))
	if balance >= MIN_BET:
		feedback.emit("筹码充足，无需补充")
	elif recovery_date == today:
		feedback.emit("今日补充已领取")
	else:
		var previous_balance := balance
		var previous_date := recovery_date
		var previous_draft := draft.duplicate()
		balance += 800
		recovery_date = today
		prepare_draft()
		if not Transaction.persist(self):
			balance = previous_balance
			recovery_date = previous_date
			draft = previous_draft
			feedback.emit("保存失败，补充未领取")
			return
		currency_rewarded.emit("chips", 800)
		feedback.emit("已领取800免费娱乐筹码")
		changed.emit()

func choose_npc_stake(id: String) -> int:
	var bank := int(npc_banks[id])
	if bank < MIN_BET:
		return 0
	var options := [100, 200, 300, 500, 800, 1000] if id == "luo" else [100, 200, 400, 600, 1000, 1500]
	var weights := PackedFloat32Array([12, 30, 26, 20, 8, 4] if id == "luo" else [8, 24, 28, 24, 12, 4])
	var cap := mini(2000, mini(bank / 100 * 100, maxi(100, int(bank * 0.06) / 100 * 100)))
	var stake: int = options[npc_bet_rng.rand_weighted(weights)]
	var history: Dictionary = streaks[id]
	if int(history.losses) >= 2:
		stake = maxi(100, int(stake * 0.65) / 100 * 100)
	elif int(history.wins) >= 2:
		stake = maxi(100, int(stake * 1.15) / 100 * 100)
	return Tables.npc_stake(stake,bank,"blackjack",table_tier) if table_tier>0 else mini(cap, stake)

func begin_round(with_player: bool, opening: int = 0) -> bool:
	if not with_player or phase != "betting" or opening < 0:
		return false
	if not tier_unlocked(table_tier):
		feedback.emit("当前身份无法在此场次开始新局")
		return false
	var stake_to_commit := opening if opening > 0 else bet
	if not valid_opening_stake(stake_to_commit):
		return false
	var previous := snapshot().duplicate(true) if persistence else {}
	bet = stake_to_commit
	seated = true
	auto_paused = true
	draft.clear()
	balance -= bet
	record_seat_bet(bet, now)
	player = new_hand(bet)
	player["settlement_id"] = Crypto.new().generate_random_bytes(16).hex_encode()
	player["double_profit_terms"] = true
	dealer = new_hand()
	# The visible pre-bet is committed once, only after the player confirms.
	var planned := {}
	for npc in npcs:
		planned[npc.id] = int(npc.stake)
	npcs.clear()
	for id in NPC_IDS:
		var stake: int = planned[id] if planned.has(id) else choose_npc_stake(id)
		stake = clampi(stake, 0, int(npc_banks[id]))
		npc_banks[id] = maxi(0, int(npc_banks[id]) - stake)
		npcs.append(new_hand(stake, id))
	# A saved shoe belongs to its current hand. A new hand starts a fresh random stream.
	rng.randomize()
	shoe = shuffled_shoe()
	dealer.packs = 1
	dealer.discards = []
	phase = "dealing"
	deal_pass = 0
	reveal_index = 0
	dealer_visible = false
	action_deadline = 0
	next_at = now + 0.7
	if not commit_stake_change(previous):
		feedback.emit("保存失败，下注未扣款，请重试")
		return false
	cue.emit("chip")
	changed.emit()
	return true

func commit_stake_change(previous: Dictionary) -> bool:
	if Transaction.persist(self):
		return true
	restore(previous)
	return false

func deal_step() -> void:
	if phase != "dealing" or deal_pass not in [0,1] or player.is_empty():
		return
	for npc in npcs:
		npc.cards.append(draw_card())
	if not player.is_empty():
		player.cards.append(draw_card())
	dealer.cards.append(draw_card())
	deal_pass += 1
	if deal_pass < 2:
		next_at = now + 2
	else:
		complete_deal()
	cue.emit("deal")

func complete_deal() -> void:
	if phase != "dealing" or deal_pass != 2:
		return
	for npc in npcs:
		npc.stood = total(npc.cards).points == 21
		npc.next_action = 0.0
	player.stood = total(player.cards).points == 21
	action_deadline = 0
	next_at = 0
	if total(dealer.cards).points == 21:
		player.stood = true
		for npc in npcs:
			npc.stood = true
		start_dealer()
	elif player.stood:
		start_npcs()
	else:
		phase = "acting"
		dealer_voice.emit("turn")
	if player.stood and total(player.cards).points == 21:
		dealer_voice.emit("twenty_one")

func can_act() -> bool:
	return phase == "acting" and not player.is_empty() and not player.stood and total(player.cards).points < 21

func can_double(super_double: bool = false) -> bool:
	return at_table and can_act() and balance > 0 and (table_tier<0 or int(player.stake)+mini(balance,int(player.stake))<=bet_limit()) and int(player.get("double_count", 0)) == (1 if super_double else 0)

func request_double(super_double: bool = false) -> Dictionary:
	if not can_double(super_double):
		return {"status": "unavailable"}
	var stake := int(player.stake)
	if balance < stake:
		return {"status": "insufficient", "round": completed_rounds, "stage": int(player.get("double_count", 0)), "stake": stake, "available": balance, "super": super_double, "hand_id": player.get("settlement_id",""), "cards": player.cards.size()}
	return {"status": "applied" if apply_double(stake) else "save_failed"}

func confirm_short_double(quote: Dictionary) -> bool:
	if not quote.has_all(["round", "stage", "stake", "available", "super"]):
		return false
	if not can_double(bool(quote["super"])) or completed_rounds != int(quote.round) or int(player.stake) != int(quote.stake) or balance != int(quote.available) or int(player.get("double_count", 0)) != int(quote.stage):
		feedback.emit("本局状态已变化，请重新选择加倍")
		return false
	if balance >= int(player.stake) or quote.get("hand_id") != player.get("settlement_id","") or quote.get("cards") != player.cards.size():
		return false
	return apply_double(balance)

func apply_double(extra: int) -> bool:
	# All stake changes happen here once; display/animations never debit the account.
	if not can_double(int(player.get("double_count", 0)) == 1) or extra != mini(balance, int(player.stake)):
		return false
	var previous := snapshot().duplicate(true) if persistence else {}
	record_seat_bet(int(player.stake), 0.0)
	balance -= extra
	player.stake = int(player.stake) + extra
	player.double_count = int(player.get("double_count", 0)) + 1
	bet = int(player.stake)
	for entry in seat_ledger:
		if int(entry.round) == completed_rounds + 1 and entry.status == "pending":
			entry.stake = int(player.stake)
			break
	if not commit_stake_change(previous):
		feedback.emit("保存失败，本次补注未扣款")
		return false
	double_applied.emit(int(player.double_count) == 2)
	dealer_voice.emit("double")
	cue.emit("chip")
	changed.emit()
	if balance == 0:
		feedback.emit("已追加全部剩余筹码，当前可用筹码为0")
	return true

func hit() -> void:
	if advancing or not at_table or not can_act():
		return
	advancing = true
	player.cards.append(draw_card())
	var points: int = total(player.cards).points
	if points >= 21:
		player.stood = true
		start_npcs()
	cue.emit("deal")
	dealer_voice.emit("bust" if points > 21 else ("twenty_one" if points == 21 else "hit"))
	action_deadline = 0
	notify()
	advancing = false

func stand() -> void:
	if advancing or not at_table or not can_act():
		return
	player.stood = true
	action_deadline = 0
	start_npcs()
	dealer_voice.emit("stand")
	notify()

func check_all_stood() -> void:
	if phase == "npc-acting":
		for npc in npcs:
			if not npc.stood:
				return
		start_dealer()

func start_npcs() -> void:
	phase = "npc-acting"
	next_at = now + 0.7
	check_all_stood()

func npc_step() -> void:
	if phase != "npc-acting":
		return
	for npc in npcs:
		if npc.stood:
			continue
		if total(npc.cards).points < 17:
			npc.cards.append(draw_card())
			cue.emit("deal")
			npc.stood = total(npc.cards).points >= 17
		else:
			npc.stood = true
		next_at = now + 0.8
		check_all_stood()
		return
	start_dealer()

func start_dealer() -> void:
	phase = "dealer"
	cue.emit("flip")
	dealer_visible = false
	action_deadline = 0
	next_at = now + 1.2

func dealer_needs_card() -> bool:
	var value := total(dealer.cards)
	return value.points < 17 or (value.points == 17 and value.soft)

func dealer_step() -> void:
	if phase != "dealer":
		return
	if dealer_needs_card():
		dealer.cards.append(draw_card())
		cue.emit("deal")
		next_at = now + 2
	else:
		settle()

func settle() -> void:
	# Settlement is entered once per round; payouts never depend on drawing/UI.
	if phase != "dealer" or dealer_needs_card():
		return
	var previous := snapshot().duplicate(true) if persistence else {}
	var queued := pending_activity_events.size()
	var seats: Array = npcs.duplicate()
	if not player.is_empty():
		seats.append(player)
	var results: Array = []
	var legacy_pool: bool = not player.is_empty() and not player.get("double_profit_terms", false)
	var pool := 0
	var shares := 1
	for npc in npcs:
		var result := outcome(npc.cards, dealer.cards, int(npc.stake))
		apply_streak_bias(npc, result)
	for seat in seats:
		var result := outcome(seat.cards, dealer.cards, int(seat.stake))
		results.append(result)
		if legacy_pool and result.result == "输":
			pool += int(seat.stake)
		elif legacy_pool and result.result == "和" and int(seat.stake) > 0:
			shares += 1
	for i in seats.size():
		var seat: Dictionary = seats[i]
		var result: Dictionary = results[i]
		if seat == player:
			var doubles := int(seat.get("double_count", 0)) if seat.get("double_profit_terms", false) else 0
			result.returned = Tables.adjusted_return(int(result.returned), int(seat.stake), Tables.blackjack_percent(table_tier, doubles))
		var bonus := pool / shares if legacy_pool and result.result == "和" and int(seat.stake) > 0 else 0
		result.returned += bonus
		var available := balance if seat == player else int(npc_banks[seat.id])
		result.returned = mini(int(result.returned), Growth.MAX_INTEGER - available)
		if legacy_pool:
			seat.pool_bonus = bonus
		seat.result = result.result
		seat.returned = int(result.returned)
		seat.net = int(result.returned) - int(seat.stake)
		if seat == player:
			balance += int(result.returned)
			if not player.get("profile_recorded", false):
				Profile.record(player_profile, "blackjack", {"stake": int(player.stake), "returned": int(result.returned), "result": str(result.result), "natural": player.cards.size() == 2 and total(player.cards).points == 21, "bust": total(player.cards).points > 21, "doubles": int(player.get("double_count", 0)), "points": total(player.cards).points, "card_count": player.cards.size(), "soft": total(player.cards).soft, "opening_ace": player.cards.slice(0, 2).any(func(card): return card.rank == "A"), "dealer_points": total(dealer.cards).points, "dealer_natural": dealer.cards.size() == 2 and total(dealer.cards).points == 21})
				player.profile_recorded = true
				var facts := ["natural"] if player.cards.size() == 2 and total(player.cards).points == 21 else []
				queue_activity_settlement("blackjack", str(player.get("settlement_id", "legacy-%s" % completed_rounds)), facts, table_tier, int(player.stake))
			record_seat_result(int(result.returned), str(result.result))
			pending_result = {"result": result.result, "stake": player.stake, "returned": result.returned, "hand": player.cards.duplicate(true), "dealer": dealer.cards.duplicate(true), "viewed": at_table}
			if legacy_pool:
				pending_result["pool_bonus"] = bonus
		else:
			npc_banks[seat.id] = int(npc_banks[seat.id]) + int(result.returned)
	for npc in npcs:
		var result := outcome(npc.cards, dealer.cards, int(npc.stake))
		npc.result = result.result
		var streak: Dictionary = streaks[npc.id]
		streak.wins = int(streak.wins) + 1 if result.result in ["赢", "Blackjack"] else 0
		streak.losses = int(streak.losses) + 1 if result.result == "输" else 0
	completed_rounds += 1
	phase = "revealing"
	dealer_visible = true
	reveal_index = 0
	next_at = now + 0.42
	if not Transaction.persist(self):
		pending_activity_events.resize(queued)
		restore(previous)
		next_at = now + 3.0
		feedback.emit("结算保存失败，暂未发放筹码，正在重试")
		return
	cue.emit("chip")
	assert(balance >= 0)

func apply_streak_bias(npc: Dictionary, initial: Dictionary) -> void:
	var streak: Dictionary = streaks[npc.id]
	var run := maxi(int(streak.wins), int(streak.losses))
	var bias := mini(10, int(run / 3) * 5)
	var target_win: bool = int(streak.losses) >= 3 and initial.result == "输"
	var target_loss: bool = int(streak.wins) >= 3 and initial.result in ["赢", "Blackjack"]
	if (not target_win and not target_loss) or rng.randf() >= bias / 100.0:
		return
	# Preserve both initial cards, including the public maximum and its position.
	for attempt in 16:
		var candidate: Array = npc.cards.slice(0, 2).duplicate(true)
		while total(candidate).points < 17 and candidate.size() < 6:
			candidate.append(draw_card())
		var result := outcome(candidate, dealer.cards, int(npc.stake))
		if (target_win and int(result.returned) > int(npc.stake)) or (target_loss and result.result == "输"):
			if dealer.has("discards"):
				dealer.discards.append_array(npc.cards.slice(2))
			npc.cards = candidate
			break
		if dealer.has("discards"):
			dealer.discards.append_array(candidate.slice(2))

func tick(timestamp: float) -> void:
	now = timestamp
	if not at_table or advancing:
		return
	# Only finite animations initiated by the player's confirm/stand/hit may advance.
	if phase not in ["dealing", "npc-acting", "dealer", "revealing"] or next_at <= 0 or now < next_at:
		return
	advancing = true
	next_at = 0
	var settling := phase == "dealer" and not dealer_needs_card()
	match phase:
		"dealing": deal_step()
		"npc-acting": npc_step()
		"dealer": dealer_step()
		"revealing":
			if reveal_index < npcs.size():
				npcs[reveal_index].revealed = true
				cue.emit("flip")
				reveal_index += 1
				next_at = now + 0.8
			else:
				phase = "result"
				next_at = 0
				dealer_voice.emit("next")
	if settling:
		changed.emit() # settle() already committed or scheduled a retry.
	else:
		notify()
	advancing = false

func notify() -> void:
	if not Transaction.persist(self) and Time.get_ticks_msec()-last_save_warning>=3000:
		last_save_warning=Time.get_ticks_msec()
		feedback.emit("存档无法读取，原档已保留；可在设置中读取有效的手动档。" if save_blocked else "自动保存失败，请检查存档目录。")
	changed.emit()

func acknowledge_result() -> void:
	if not pending_result.is_empty():
		pending_result.viewed = true
		notify()

func game_snapshot() -> Dictionary:
	return {"npc_bet_state": str(npc_bet_rng.state), "table_tier": table_tier, "graphics_options": graphics_options.duplicate(), "slots_pending": slots_pending, "slots_last": slots_last, "graphics_quality": graphics_quality, "cash_balance": cash_balance, "seat_started_at": seat_started_at, "seat_ledger": seat_ledger, "version": 1, "balance": balance, "bet": bet, "draft": draft, "phase": phase, "player": player, "dealer": dealer, "npcs": npcs, "shoe": shoe, "npc_banks": npc_banks, "streaks": streaks, "seated": seated, "auto_paused": auto_paused, "next_at": next_at, "action_deadline": action_deadline, "deal_pass": deal_pass, "reveal_index": reveal_index, "dealer_visible": dealer_visible, "pending_result": pending_result, "recovery_date": recovery_date, "muted": muted, "ui_style": ui_style, "completed_rounds": completed_rounds, "saved_at": now, "rng_state": str(rng.state)}

func valid_game_record(data: Dictionary, saved_tier: int) -> bool:
	if not Growth.integer(data.get("bet")) or int(data.bet) <= 0:
		return false
	for key in ["player", "dealer", "npc_banks", "streaks", "pending_result"]:
		if not data.get(key) is Dictionary:
			return false
	for key in ["npcs", "shoe", "draft"]:
		if not data.get(key) is Array:
			return false
	if data.npcs.size() != 2 or data.get("phase", "") not in ["dealing", "acting", "npc-acting", "dealer", "revealing", "result", "seat-window", "collecting", "betting"]:
		return false
	if not data.npcs[0] is Dictionary or not data.npcs[1] is Dictionary:
		return false
	if data.dealer.is_empty() or data.npcs[0].is_empty() or data.npcs[1].is_empty():
		return false
	if data.npcs[0].get("id", "") not in NPC_IDS or data.npcs[1].get("id", "") not in NPC_IDS or data.npcs[0].id == data.npcs[1].id:
		return false
	for hand in [data.player, data.dealer] + data.npcs:
		if hand.is_empty():
			continue
		if not hand.get("cards") is Array or not hand.has_all(["stood", "stake", "result", "next_action", "id", "revealed"]):
			return false
		if hand.has("double_count"):
			if not hand.double_count is int and not hand.double_count is float:
				return false
			if int(hand.double_count) not in [0, 1, 2] or float(hand.double_count) != float(int(hand.double_count)):
				return false
		for card in hand.cards:
			if not valid_card(card):
				return false
	for card in data.shoe:
		if not valid_card(card):
			return false
	if not valid_round(data):
		return false
	for id in NPC_IDS:
		var streak: Variant = data.streaks.get(id)
		if not Growth.integer(data.npc_banks.get(id)) or not streak is Dictionary or not Growth.integer(streak.get("wins")) or not Growth.integer(streak.get("losses")):
			return false
	for value in data.draft:
		if not Growth.integer(value):
			return false
		if int(value) not in Tables.denominations(int(saved_tier)) and not (data.draft.size() == 1 and int(value) == mini(int(data.balance), Tables.maximum("blackjack", int(saved_tier))) and int(value) > 0):
			return false
	if not data.get("seat_ledger", []) is Array:
		return false
	for entry in data.get("seat_ledger", []):
		if not entry is Dictionary or not entry.has_all(["round", "started_at", "settled_at", "stake", "returned", "net", "status", "result"]):
			return false
		if entry.status not in ["pending", "settled"]:
			return false
		for field in ["round", "started_at", "settled_at", "stake", "returned", "net"]:
			if not entry[field] is int and not entry[field] is float:
				return false
		if int(entry.stake) < 0 or int(entry.returned) < 0 or (entry.status == "settled" and int(entry.net) != int(entry.returned) - int(entry.stake)):
			return false
	for field in ["cash_balance", "completed_rounds", "deal_pass", "reveal_index"]:
		if not Growth.integer(data.get(field, 0)):
			return false
	for field in ["seat_started_at", "next_at", "action_deadline"]:
		var value: Variant = data.get(field, 0)
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	for field in ["seated", "auto_paused", "dealer_visible", "muted"]:
		if data.has(field) and not data[field] is bool:
			return false
	if data.has("recovery_date") and not data.recovery_date is String:
		return false
	return true

func restore_game_record(data: Dictionary, saved_tier: int) -> void:
	for key in ["bet", "draft", "phase", "player", "dealer", "npcs", "shoe", "npc_banks", "streaks", "seated", "auto_paused", "next_at", "action_deadline", "deal_pass", "reveal_index", "dealer_visible", "pending_result", "recovery_date", "completed_rounds", "seat_started_at", "seat_ledger"]:
		if data.has(key):
			set(key, data[key])
	table_tier = int(saved_tier)
	rng.state = str(data.get("rng_state", "0")).to_int()
	if data.has("npc_bet_state"):
		npc_bet_rng.state = str(data.npc_bet_state).to_int()

static func valid_round(data: Dictionary) -> bool:
	for hand in [data.player, data.dealer] + data.npcs:
		if not hand.is_empty() and (not Growth.integer(hand.stake) or not hand.stood is bool or not hand.revealed is bool):
			return false
	# Older snapshots have no physical serials or discard pile.
	if not data.dealer.has("packs"):
		return true
	var packs: Variant = data.dealer.packs
	if not Growth.integer(packs) or packs < 1 or not data.dealer.get("discards") is Array:
		return false
	if data.player.is_empty() or data.player.stake != data.bet or data.player.stake <= 0:
		return false
	var paid: bool = data.phase in ["revealing","result"]
	if not Growth.integer(data.get("deal_pass")) or not Growth.integer(data.get("reveal_index")):
		return false
	if data.get("dealer_visible") != paid or int(data.deal_pass) not in ([0,1] if data.phase=="dealing" else [2]):
		return false
	if data.phase not in ["dealing","acting","npc-acting","dealer","revealing","result"]:
		return false
	if int(data.reveal_index) not in [0,1,2] or (not paid and data.reveal_index != 0):
		return false
	var seen := {}
	var piles := [data.shoe, data.dealer.discards]
	for hand in [data.player, data.dealer] + data.npcs:
		if hand.cards.size() < data.deal_pass or (data.phase=="dealing" and hand.cards.size()!=data.deal_pass):
			return false
		piles.append(hand.cards)
	for pile in piles:
		for card in pile:
			if not valid_card(card) or not Growth.integer(card.get("uid")):
				return false
			var uid := int(card.uid)
			if uid >= int(packs)*PACK_SIZE or seen.has(uid) or card.rank != RANKS[uid%13] or card.suit != SUITS[(uid%52)/13]:
				return false
			seen[uid] = true
	return seen.size() == int(packs)*PACK_SIZE

static func valid_card(value: Variant) -> bool:
	return value is Dictionary and value.get("rank", "") in RANKS and value.get("suit", "") in SUITS

func next_due() -> float:
	return next_at if at_table and phase in ["dealing", "npc-acting", "dealer", "revealing"] else 0.0
