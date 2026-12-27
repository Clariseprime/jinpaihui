extends Node

const Tx = preload("res://scripts/wallet_transaction.gd")

signal changed
signal settled(result: Dictionary)

const NAMES := ["樱桃", "柠檬", "葡萄", "金铃", "BAR", "幸运7", "钻石", "皇冠"]
const WEIGHTS := [24, 20, 16, 12, 10, 8, 6, 4]
# One million combinations in the original weighted three-reel distribution.
const DRAW_SCALE := 1000000
const PAIR_TICKETS := 389280
const TIER_TRIPLE_TICKETS := [24000, 22400, 21200, 20000]
const TRIPLE_WEIGHTS := [13824, 8000, 4096, 1728, 1000, 512, 216, 64]
const MULTIPLIERS := [8, 12, 20, 30, 50, 80, 150, 300]
# Thresholds scale with the maximum wager to keep last-spin stake increases bounded.
const VISIT_STEPS := [64, 170, 340]
const VISIT_SYMBOLS := [0, 1, 2]
const HIGH_STEPS := [2100, 3400, 5400, 10000, 20000]

static func empty_high() -> Array:
	var pools := []
	for tier in 4:
		pools.append([0, 0, 0, 0, 0])
	return pools

const BETS := [100, 200, 500, 1000, 2000, 5000]
const Tables := preload("res://scripts/table_tiers.gd")
var table_tier := -1
var wallet: Node
var bet := 100
var spinning := false
var begin_error := ""
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	# Debit and predetermined outcome share the wallet's atomic save. Recover once.
	if not wallet.slots_pending.is_empty():
		finish()

static func evaluate(symbols: Array, stake: int, tier: int = -1) -> Dictionary:
	var multiplier := 0
	if symbols[0] == symbols[1] and symbols[1] == symbols[2]:
		multiplier = MULTIPLIERS[int(symbols[0])]
	elif symbols[0] == symbols[1] or symbols[0] == symbols[2] or symbols[1] == symbols[2]:
		multiplier = 1
	var returned:=Tables.adjusted_return(stake*multiplier,stake,Tables.percent("slots",tier))
	return {"symbols": symbols.duplicate(), "stake": stake, "multiplier": multiplier, "returned": returned, "net": returned-stake}

static func valid_saved_records(data: Dictionary) -> bool:
	for field in ["slots_pending", "slots_last"]:
		var entry: Variant = data.get(field, {})
		if not entry is Dictionary:
			return false
		if entry.is_empty():
			continue
		if not entry.has_all(["symbols", "stake", "returned", "net", "multiplier"]):
			return false
		if not entry.symbols is Array or entry.symbols.size() != 3:
			return false
		for symbol in entry.symbols:
			if not valid_integer(symbol) or symbol >= MULTIPLIERS.size():
				return false
		var tier: Variant = entry.get("tier", -1)
		if not (tier is int or tier is float) or tier < -1 or tier > 3 or tier != int(tier):
			return false
		if not valid_integer(entry.stake) or not Tables.slots_bets(int(tier)).has(int(entry.stake)):
			return false
		var expected := evaluate(entry.symbols, int(entry.stake), int(tier))
		if entry.has("credit_limit"):
			if field != "slots_last" or not valid_integer(entry.credit_limit) or entry.credit_limit >= expected.returned:
				return false
			expected.returned = int(entry.credit_limit)
			expected.net = int(expected.returned) - int(entry.stake)
		for key in ["returned", "net", "multiplier"]:
			if not (entry[key] is float or entry[key] is int) or entry[key] != expected[key]:
				return false
	return true

static func valid_integer(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= Tx.LIMIT and value == int(value)

func draw_symbol() -> int:
	var ticket := rng.randi_range(0, 99)
	for i in WEIGHTS.size():
		ticket -= WEIGHTS[i]
		if ticket < 0:
			return i
	return 7

static func triple_tickets(tier: int) -> int:
	return TIER_TRIPLE_TICKETS[clampi(tier, 0, 3)]

func draw_result(tier: int) -> Array:
	var triple_limit := triple_tickets(tier)
	var ticket := rng.randi_range(0, DRAW_SCALE - 1)
	if ticket < triple_limit:
		var symbol := rng.rand_weighted(PackedFloat32Array(TRIPLE_WEIGHTS))
		return [symbol, symbol, symbol]
	var want_pair := ticket < triple_limit + PAIR_TICKETS
	# Keep the original symbol distribution within the selected outcome category.
	while true:
		var a := draw_symbol()
		var b := draw_symbol()
		var c := draw_symbol()
		var is_pair := a == b or a == c or b == c
		if not (a == b and b == c) and is_pair == want_pair:
			return [a, b, c]
	return []

static func pity_target(tier: int, stage: int) -> int:
	return int(VISIT_STEPS[stage]) * int(Tables.slots_bets(tier).back())

func pity_stake() -> int:
	return int(wallet.slots_pity[maxi(0, table_tier)])

func next_pity_stage() -> int:
	var stake := pity_stake()
	for stage in VISIT_STEPS.size():
		if stake < pity_target(table_tier, stage):
			return stage
	return 0

func next_pity_target() -> int:
	return pity_target(table_tier, next_pity_stage())

func begin(forced: Array = []) -> bool:
	begin_error = ""
	if not wallet.tier_unlocked(table_tier):
		begin_error = "当前身份无法在此场次开始新局"
		return false
	if spinning or not wallet.slots_pending.is_empty() or bet > wallet.balance or not bets().has(bet):
		return false
	var preview: bool = not wallet.persistence and forced.size() == 3
	var stage := next_pity_stage()
	var tier := maxi(0, table_tier)
	var previous := pity_stake()
	var guaranteed := not preview and previous + bet >= pity_target(tier, stage)
	var old: Array = wallet.slots_high[tier]
	var high := old.duplicate()
	var awarded := -1
	if not preview:
		var limit := int(Tables.slots_bets(tier).back())
		for i in HIGH_STEPS.size():
			high[i] = int(high[i]) + bet
		if not guaranteed:
			for i in range(4, -1, -1):
				var target := limit * int(HIGH_STEPS[i])
				if int(high[i]) >= target:
					high[i] -= target
					awarded = i + 3
					break
	var symbols: Array
	if preview:
		symbols = forced.duplicate()
	elif guaranteed:
		var symbol: int = VISIT_SYMBOLS[stage]
		symbols = [symbol, symbol, symbol]
	elif awarded >= 0:
		symbols = [awarded, awarded, awarded]
	else:
		symbols = draw_result(table_tier)
	var pending := evaluate(symbols, bet, table_tier)
	pending["tier"] = table_tier
	pending["started_at"] = Time.get_unix_time_from_system()
	pending["settlement_id"] = Crypto.new().generate_random_bytes(16).hex_encode()
	if guaranteed:
		pending["visit_milestone"] = stage + 1
	var changes := {"slots_pending": pending, "balance": wallet.balance - bet}
	if not preview:
		var highs: Array = wallet.slots_high.duplicate()
		var pity: Array = wallet.slots_pity.duplicate()
		highs[tier] = high
		pity[tier] = 0 if guaranteed and stage == VISIT_STEPS.size() - 1 else previous + bet
		changes["slots_high"] = highs
		changes["slots_pity"] = pity
	if not Tx.apply(wallet, changes):
		begin_error = "保存失败，本次未扣款"
		return false
	spinning = true
	wallet.changed.emit()
	changed.emit()
	return true

func finish() -> void:
	if wallet.slots_pending.is_empty():
		return
	var result: Dictionary = wallet.slots_pending.duplicate(true)
	var profile: Dictionary = wallet.player_profile.duplicate(true)
	var old_balance: int = wallet.balance
	var queued: int = wallet.pending_activity_events.size()
	var capacity := Tx.LIMIT - old_balance
	if int(result.returned) > capacity:
		result["credit_limit"] = capacity
		result.returned = capacity
		result.net = capacity - int(result.stake)
	wallet.Profile.record(profile, "slots", {"stake": int(result.stake), "returned": int(result.returned), "result": "赢" if int(result.net) > 0 else ("和" if int(result.net) == 0 else "输"), "symbols": result.symbols})
	var facts := []
	if int(result.returned) > 0:
		facts.append("payout")
	if result.symbols[0] == result.symbols[1] and result.symbols[1] == result.symbols[2]:
		facts.append("triple")
	var settlement_id := str(result.get("settlement_id", result.get("started_at", result)))
	wallet.queue_activity_settlement("slots", settlement_id, facts, int(result.get("tier", -1)), int(result.stake))
	var changes := {"balance": old_balance + int(result.returned), "player_profile": profile,
		"slots_last": result, "slots_pending": {}}
	if not Tx.settle(wallet, changes, queued):
		wallet.feedback.emit("结算保存失败，本次派彩未入账")
		spinning = false
		changed.emit()
		return
	spinning = false
	wallet.changed.emit()
	changed.emit()
	settled.emit(result)

func bets() -> Array:
	return Tables.slots_bets(table_tier)

func choose_bet(value: int) -> void:
	if spinning or not bets().has(value): return
	bet=value
	changed.emit()

func adjust(direction: int) -> void:
	if spinning:
		return
	var ladder:=bets()
	var index: int = ladder.find(bet)
	bet = ladder[clampi(index + direction, 0, ladder.size() - 1)]
	changed.emit()
