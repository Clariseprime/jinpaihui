extends RefCounted

const TIERS := ["试手", "常玩", "进阶", "大额"]
const CHIP_COSTS := [250, 750, 1500, 3000]
const DIAMOND_COSTS := [8, 16, 32, 64]
const CHIPS_PER_CASH := 4
const CASH_PER_DIAMOND := 100

static func quick_tier(kind: String, ceiling: int, funds: int) -> int:
	var maximum := clampi(ceiling, 0, TIERS.size() - 1)
	for tier in range(maximum, -1, -1):
		if int(quote(kind, tier).cost) <= funds:
			return tier
	return maximum

static func quote(kind: String, tier: int) -> Dictionary:
	if tier < 0 or tier >= TIERS.size():
		return {}
	match kind:
		"chips":
			return {"source": "cash_balance", "target": "balance", "source_name": "现金", "target_name": "筹码", "cost": CHIP_COSTS[tier], "amount": CHIP_COSTS[tier] * CHIPS_PER_CASH}
		"cash":
			return {"source": "diamond_balance", "target": "cash_balance", "source_name": "钻石", "target_name": "现金", "cost": DIAMOND_COSTS[tier], "amount": DIAMOND_COSTS[tier] * CASH_PER_DIAMOND}
	return {}
