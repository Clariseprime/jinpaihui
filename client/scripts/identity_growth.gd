extends RefCounted

const POLICY := {
	"remind": 30, "review": 60, "demote": 90, "recover": 8,
	"maintenance_credit": 6,
	"grants": [[900, 3600], [7200, 28800], [72000, 320000]],
	"stage_minimum": [[25, 100], [50, 200], [200, 2000]],
	"recovery_assets": [[800, 3200], [3200, 12000], [16000, 64000]],
	"rules": [
		{"cash": 2400, "chips": 9600, "count": 30, "stage_count": 24, "cash_wagered": 3600, "chips_wagered": 18000},
		{"cash": 12000, "chips": 48000, "count": 130, "stage_count": 60, "cash_wagered": 32000, "chips_wagered": 160000},
		{"cash": 100000, "chips": 400000, "count": 420, "stage_count": 160, "cash_wagered": 180000, "chips_wagered": 1200000},
	],
}
const NAMES := ["新手宾客", "正式富户", "尊享大户", "顶富神豪"]
const GAMES := ["blackjack", "dice", "slots", "doudizhu"]
const MAX_INTEGER := 9007199254740991

static func fresh() -> Dictionary:
	return {"schema":1, "revision":0, "current":0, "highest":0,
		"count":0, "tiers":[0,0,0,0], "cash_wagered":0, "chips_wagered":0,
		"peak_cash":0, "peak_chips":0, "low_count":0, "notice":"",
		"tickets":{}, "applications":{}, "receipts":{}, "recovery_count":0,
		"migration":{"done":false, "unknown_tier_count":0}}

static func integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= MAX_INTEGER and float(value) == floorf(float(value))

static func valid_policy(policy: Dictionary) -> bool:
	if not policy.get("rules") is Array or policy.rules.size() != 3:
		return false
	for field in ["remind", "review", "demote", "recover"]:
		if not integer(policy.get(field)) or policy[field] <= 0: return false
	if not (policy.remind < policy.review and policy.review < policy.demote): return false
	for rule in policy.rules:
		if not rule is Dictionary: return false
		for field in ["cash", "chips", "count", "stage_count", "cash_wagered", "chips_wagered"]:
			if not integer(rule.get(field)) or rule[field] <= 0: return false
	return true

static func valid(state: Dictionary) -> bool:
	var defaults := fresh()
	if not state.has_all(defaults.keys()) or state.schema != 1: return false
	for field in ["revision", "current", "highest", "count", "cash_wagered", "chips_wagered", "peak_cash", "peak_chips", "low_count", "recovery_count"]:
		if not integer(state[field]): return false
	if state.current > state.highest or state.highest > 3 or not state.notice is String: return false
	if not state.tiers is Array or state.tiers.size() != 4: return false
	var known := 0
	for amount in state.tiers:
		if not integer(amount): return false
		known += int(amount)
	if known > state.count: return false
	for field in ["tickets", "applications", "receipts", "migration"]:
		if not state[field] is Dictionary: return false
	if not state.migration.get("done") is bool or not integer(state.migration.get("unknown_tier_count")): return false
	if state.migration.unknown_tier_count != state.count - known: return false
	for key in state.tickets:
		if key not in ["1","2","3"] or state.tickets[key] not in ["available","used"]: return false
	for key in state.applications:
		if key not in ["1","2","3"] or state.applications[key] not in ["passed","returned"]: return false
	for key in state.receipts:
		if not key is String or key.is_empty() or key.length() > 200 or state.receipts[key] != true: return false
	var grants: Variant = state.get("grants", {})
	if not grants is Dictionary: return false
	for key in grants:
		if key not in ["0", "1", "2"] or grants[key] not in ["cash_balance", "balance"]: return false
	var qualified: Variant = state.get("qualified", [0, 0, 0])
	if not qualified is Array or qualified.size() != 3: return false
	for i in 3:
		if not integer(qualified[i]) or qualified[i] > state.tiers[i]: return false
	var top: Variant = state.get("top_progress", [[0, 0], [0, 0], [0, 0], [0, 0]])
	if not top is Array or top.size() != 4 or not integer(state.get("top_awarded", 0)) or state.get("top_awarded", 0) > 4: return false
	for row in top:
		if not row is Array or row.size() != 2 or not integer(row[0]) or not integer(row[1]): return false
	return true

static func wallet_valid(snapshot: Dictionary) -> bool:
	return integer(snapshot.get("cash_balance")) and integer(snapshot.get("balance")) and integer(snapshot.get("diamond_balance"))

static func asset_met(state: Dictionary, wallet: Dictionary, policy: Dictionary, target: int) -> bool:
	var rule: Dictionary = policy.rules[target - 1]
	return int(wallet.cash_balance) >= int(rule.cash) or int(wallet.balance) >= int(rule.chips)

static func eligible(state: Dictionary, wallet: Dictionary, policy: Dictionary, target: int) -> bool:
	if target <= state.highest:
		var reserve: Array = policy.get("recovery_assets", [])
		var assets := asset_met(state, wallet, policy, target)
		if not reserve.is_empty():
			assets = wallet.cash_balance >= reserve[target - 1][0] or wallet.balance >= reserve[target - 1][1]
		return assets and state.recovery_count >= policy.recover
	if not asset_met(state, wallet, policy, target): return false
	var rule: Dictionary = policy.rules[target - 1]
	var cash_path: bool = wallet.cash_balance >= rule.cash and state.cash_wagered >= rule.cash_wagered
	var chips_path: bool = wallet.balance >= rule.chips and state.chips_wagered >= rule.chips_wagered
	var stages: Array = state.get("qualified", [0, 0, 0]) if policy.has("stage_minimum") else state.tiers
	return state.count >= rule.count and stages[target - 1] >= rule.stage_count and (cash_path or chips_path)

static func refresh(state: Dictionary, wallet: Dictionary, policy: Dictionary) -> void:
	state.peak_cash = maxi(int(state.peak_cash), int(wallet.cash_balance))
	state.peak_chips = maxi(int(state.peak_chips), int(wallet.balance))
	var target := int(state.current) + 1
	if target <= 3 and eligible(state, wallet, policy, target):
		state.tickets[str(target)] = "available"

static func apply_stage_grant(state: Dictionary, wallet: Dictionary, policy: Dictionary, currency: String, tier: int) -> void:
	var stage := int(state.current)
	var grants: Array = policy.get("grants", [])
	var receipts: Dictionary = state.get("grants", {})
	if stage >= grants.size() or tier != stage or state.highest != stage or receipts.has(str(stage)):
		return
	var rule: Dictionary = policy.rules[stage]
	var stages: Array = state.get("qualified", state.tiers)
	if state.count < rule.count or stages[stage] < rule.stage_count or state[currency] < rule[currency]:
		return
	var cash := currency == "cash_wagered"
	var field := "cash_balance" if cash else "balance"
	var amount: int = grants[stage][0 if cash else 1]
	wallet[field] = mini(MAX_INTEGER, int(wallet[field]) + amount)
	receipts[str(stage)] = field
	state["grants"] = receipts

static func apply_top_grant(state: Dictionary, wallet: Dictionary, operation: Dictionary) -> void:
	const Config = preload("res://scripts/doudizhu_config.gd")
	var rung := int(state.get("top_awarded", 0))
	if state.current != 3 or operation.tier != 3 or operation.game != "doudizhu" or rung >= 4:
		return
	var base: int = Config.TOP_STAKES[rung]
	if operation.get("base_stake", 0) != base:
		return
	var progress: Array = state.get("top_progress", [[0, 0], [0, 0], [0, 0], [0, 0]])
	progress[rung][0] += 1
	progress[rung][1] += mini(int(operation.wager), base * 8)
	state["top_progress"] = progress
	var rounds: int = Config.TOP_FUNDING_ROUNDS[rung]
	if progress[rung][0] >= rounds and progress[rung][1] >= base * rounds * 3:
		var entry := Config.top_minimum(Config.TOP_STAKES[rung + 1])
		wallet.cash_balance = maxi(int(wallet.cash_balance), entry * Config.TOP_FUNDING_MULTIPLE)
		state["top_awarded"] = rung + 1

# Returns a new full wallet snapshot. Caller publishes it only after one successful save.
static func propose(snapshot: Dictionary, operation: Dictionary, policy: Dictionary) -> Dictionary:
	if not valid_policy(policy) or not wallet_valid(snapshot): return {"ok":false, "reason":"invalid_input"}
	var draft := snapshot.duplicate(true)
	var state: Dictionary = draft.get("identity_profile", fresh())
	if not valid(state): return {"ok":false, "reason":"invalid_state"}
	draft.identity_profile = state
	var result := "refreshed"
	match operation.get("type", ""):
		"settlement":
			if operation.get("player") != true or operation.get("completed") != true or operation.get("game") not in GAMES:
				return {"ok":false, "reason":"not_player_settlement"}
			if not operation.get("event_id") is String or operation.event_id.is_empty() or operation.event_id.length() > 200:
				return {"ok":false, "reason":"invalid_id"}
			if state.receipts.has(operation.event_id): return {"ok":false, "reason":"duplicate"}
			if not integer(operation.get("tier")) or operation.tier > 3 or not integer(operation.get("wager")) or operation.wager <= 0:
				return {"ok":false, "reason":"invalid_settlement"}
			var currency := "cash_wagered" if operation.game == "doudizhu" else "chips_wagered"
			if state.count >= MAX_INTEGER or state[currency] > MAX_INTEGER - operation.wager or state.revision >= MAX_INTEGER:
				return {"ok":false, "reason":"overflow"}
			state.receipts[operation.event_id] = true
			state.count += 1
			state.tiers[int(operation.tier)] += 1
			state[currency] += int(operation.wager)
			if policy.has("stage_minimum") and operation.tier < 3:
				var qualified: Array = state.get("qualified", [0, 0, 0])
				if operation.wager >= policy.stage_minimum[int(operation.tier)][0 if currency == "cash_wagered" else 1]:
					qualified[int(operation.tier)] += 1
				state["qualified"] = qualified
			if operation.tier >= state.current:
				state.low_count = maxi(0, int(state.low_count) - int(policy.get("maintenance_credit", state.low_count)))
				state.notice = "review" if state.low_count >= policy.review else ("reminder" if state.low_count >= policy.remind else "")
			else:
				state.low_count += 1
				state.notice = "review" if state.low_count >= policy.review else ("reminder" if state.low_count >= policy.remind else "")
			if state.current < state.highest and operation.tier >= state.current:
				state.recovery_count = mini(int(policy.recover), int(state.recovery_count) + 1)
			if state.current > 0 and state.low_count >= policy.demote:
				state.current -= 1
				state.low_count = 0
				state.recovery_count = 0
				state.notice = "demoted"
				# A previous recovery ticket cannot bypass the new recovery period.
				state.tickets.erase(str(int(state.current) + 1))
			apply_stage_grant(state, draft, policy, currency, int(operation.tier))
			if policy.has("stage_minimum"):
				apply_top_grant(state, draft, operation)
			result = "recorded"
		"apply":
			var target := int(state.current) + 1
			if target > 3 or state.tickets.get(str(target)) != "available": return {"ok":false, "reason":"no_ticket"}
			if eligible(state, draft, policy, target):
				state.current = target
				state.highest = maxi(int(state.highest), target)
				state.tickets[str(target)] = "used"
				state.applications[str(target)] = "passed"
				state.low_count = 0
				state.recovery_count = 0
				state.notice = ""
				result = "passed"
			else:
				state.applications[str(target)] = "returned"
				result = "returned"
		"refresh": pass
		_: return {"ok":false, "reason":"invalid_operation"}
	if state.revision >= MAX_INTEGER: return {"ok":false, "reason":"overflow"}
	refresh(state, draft, policy)
	state.revision += 1
	return {"ok":true, "result":result, "snapshot":draft}

static func commit(snapshot: Dictionary, operation: Dictionary, policy: Dictionary, writer: Callable) -> Dictionary:
	var proposal := propose(snapshot, operation, policy)
	if not proposal.ok: return proposal
	if not writer.is_valid() or not writer.call(proposal.snapshot): return {"ok":false, "reason":"save_failed"}
	return proposal

# Keep the live state, including legitimate demotion/used tickets, across manual rewind.
static func manual_candidate(manual: Dictionary, live: Dictionary) -> Dictionary:
	if not wallet_valid(manual) or not valid(live.get("identity_profile", {})): return {}
	var draft := manual.duplicate(true)
	draft.identity_profile = live.identity_profile.duplicate(true)
	return draft

static func migrate(snapshot: Dictionary) -> Dictionary:
	if not wallet_valid(snapshot): return {}
	if snapshot.has("identity_profile"):
		return snapshot.duplicate(true) if valid(snapshot.identity_profile) else {}
	var profile: Variant = snapshot.get("player_profile", {})
	if not preload("res://scripts/player_profile.gd").valid(profile): return {}
	var draft := snapshot.duplicate(true)
	var state := fresh()
	for game in GAMES:
		var stats: Dictionary = profile.games[game]
		if not integer(stats.count) or state.count > MAX_INTEGER - stats.count: return {}
		state.count += int(stats.count)
		if game != "doudizhu":
			if not integer(stats.wagered) or state.chips_wagered > MAX_INTEGER - stats.wagered: return {}
			state.chips_wagered += int(stats.wagered)
	state.migration = {"done":true, "unknown_tier_count":state.count}
	state.peak_cash = int(draft.cash_balance)
	state.peak_chips = int(draft.balance)
	draft.identity_profile = state
	return draft

static func public_view(state: Dictionary) -> Dictionary:
	var target := int(state.current) + 1
	return {"identity":NAMES[int(state.current)], "highest":NAMES[int(state.highest)],
		"next":NAMES[target] if target <= 3 else "", "ticket":state.tickets.get(str(target), "missing"),
		"application":state.applications.get(str(target), "none"), "notice":state.notice}

static func visible_tiers(state: Dictionary) -> Array:
	return range(int(state.current) + 1)

static func can_enter(state: Dictionary, game: String, tier: int, wallet: Dictionary, minimum: int) -> bool:
	if not valid(state) or not wallet_valid(wallet) or game not in GAMES or tier < 0 or tier > state.current or minimum <= 0:
		return false
	return int(wallet.cash_balance if game == "doudizhu" else wallet.balance) >= minimum
