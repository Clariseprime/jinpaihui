extends RefCounted

# First playable defaults; user may revise these without changing the logic module.
const BASE_STAKE := 100
const MULTIPLIER_CAP := 16
const STAKES := {"新手":25,"中级":50,"老手":100,"顶富":200}
const TOP_STAKES := [200, 5000, 50000, 500000, 5000000]
const TOP_NAMES := ["入门桌", "进阶桌", "高额桌", "千万桌", "亿级桌"]
const TOP_FUNDING_ROUNDS := [40, 55, 75, 100]
const TOP_FUNDING_MULTIPLE := 4
const RECOVERY_STAKE := 5
const RECOVERY_CAP := 4
const RECOVERY_MINIMUM := 2 * RECOVERY_STAKE * RECOVERY_CAP

static func regular_stake(tier: String, balance: int) -> int:
	var base: int = STAKES[tier]
	return RECOVERY_STAKE if tier == "新手" and balance < 2 * base * MULTIPLIER_CAP else base

static func top_minimum(stake: int) -> int:
	return stake if stake == TOP_STAKES[0] else stake * 32
# Internal guard above the maximum reachable multiplier of a 54-card round.
const TOP_ENGINE_LIMIT := 1000000000
const TURN_SECONDS := 30.0
const DEAL_DIFFICULTY := "新手" # K=1: no hand selection in favour of NPCs.
const AI_DIFFICULTY := "中级"
const NPC_IDS := ["luo", "shen"]
const NPC_NAMES := ["洛川", "沈知夏"]
const MAX_RISK := 2 * BASE_STAKE * MULTIPLIER_CAP
