extends RefCounted

const DAY_SECONDS := 86400
const UTC8_SECONDS := 28800

static func daily_cycles(at: float) -> Dictionary:
	var day := floori((at + UTC8_SECONDS) / DAY_SECONDS)
	var start := day * DAY_SECONDS - UTC8_SECONDS
	var cycles := {}
	for index in STAGES.size():
		var rewards := {}
		for stage in STAGES[index]:
			rewards[stage[0]] = stage[4]
		cycles[index] = {"id": "daily:%d:%d" % [day, index], "start": start, "end": start + DAY_SECONDS, "rewards": rewards}
	return cycles
const GAMES := ["blackjack", "dice", "slots", "doudizhu"]
const OBJECTIVES := [
	["play:blackjack", "play:dice", "play:slots", "play:doudizhu"],
	["play:blackjack", "natural"],
	["dice:small", "dice:tie", "dice:big"],
	["play:slots", "payout", "triple"],
	["role:landlord", "role:farmer"]
]
# Each row contains a stable stage ID, condition, progress key, threshold and suggested reward.
const STAGES := [
	[["two", "完成 2 种玩法", "distinct", 2, 80], ["three", "完成 3 种玩法", "distinct", 3, 120], ["four", "完成 4 种玩法", "distinct", 4, 200], ["advance", "任意中级桌结算 1 局", "tier_mid", 1, 35], ["expert", "老手及以上结算 2 局", "tier_high", 2, 70]],
	[["three", "完成 3 手", "play:blackjack", 3, 75], ["five", "完成 5 手", "play:blackjack", 5, 100], ["natural", "起手 21 点", "natural", 1, 150], ["advance", "中级桌结算 2 手", "tier_mid", 2, 45], ["expert", "老手及以上结算 1 手", "tier_high", 1, 65]],
	[["one", "完成 1 种选择", "distinct", 1, 30], ["three", "完成 3 种选择", "distinct", 3, 90], ["correct", "正确猜中一次", "correct", 1, 100], ["tie", "猜中和局一次", "correct_tie", 1, 60], ["expert", "老手及以上结算 2 局", "tier_high", 2, 65]],
	[["three", "完成 3 转", "play:slots", 3, 50], ["five", "完成 5 转", "play:slots", 5, 100], ["payout", "获得一次派彩", "payout", 1, 100], ["triple", "三个图案相同", "triple", 1, 150], ["expert", "顶富桌结算 2 转", "tier_top", 2, 85]],
	[["landlord", "完成地主对局", "role:landlord", 1, 25], ["farmer", "完成农民对局", "role:farmer", 1, 25], ["win", "净赢一局", "cash_win", 1, 50], ["advance", "中级桌结算 1 局", "tier_mid", 1, 15], ["expert", "老手及以上结算 1 局", "tier_high", 1, 30]]
]

static func phase(cycle: Dictionary, now: float) -> String:
	if cycle.is_empty() or now < float(cycle.start):
		return "pending"
	return "active" if now < float(cycle.end) else "ended"

static func distinct(index: int, counts: Dictionary) -> int:
	var result := 0
	for key in OBJECTIVES[index]:
		result += int(int(counts.get(key, 0)) > 0)
	return result

static func progress(index: int, row: Array, counts: Dictionary) -> int:
	return distinct(index, counts) if row[2] == "distinct" else int(counts.get(row[2], 0))

static func add_event(state: Dictionary, cycles: Dictionary, game: String, round_id: String, facts: Array, at: float) -> void:
	for index in cycles:
		var cycle: Dictionary = cycles[index]
		if phase(cycle, at) != "active" or (index > 0 and game != GAMES[index - 1]):
			continue
		var record: Dictionary = state.get(cycle.id, {"counts": {}, "seen": {}, "claimed": {}})
		var key := game + ":" + round_id
		if record.seen.has(key):
			continue
		record.seen[key] = true
		for fact in ["play:" + game] + facts:
			var count := int(record.counts.get(fact, 0)) + 1
			record.counts[fact] = 1 if index in [0, 2, 4] and fact in OBJECTIVES[index] else count
		state[cycle.id] = record

static func valid(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	for record in state.values():
		if not record is Dictionary:
			return false
		for field in ["counts", "seen", "claimed"]:
			if not record.get(field) is Dictionary:
				return false
		for count in record.counts.values():
			if not (count is int or count is float) or not is_finite(float(count)) or count < 0 or count != floorf(float(count)):
				return false
	return true
