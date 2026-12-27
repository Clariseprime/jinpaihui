extends RefCounted
## 纯结算（SPEC §8、RULES.md §9/§10、CONTRACT.md §7）。
##
## 只做整数零和计算：不读写 balance/cash_balance、不调用 notify、不新建账户、
## 不写 player_profile。真实钱包与持久化事务由维护方负责。
##
## 口径：
##   multiplier = min(bid × 2^(炸弹数 + 王炸数 + 春天或反春), multiplier_cap)
##   地主胜：地主 +2·b·m，两农民各 -b·m
##   农民胜：地主 -2·b·m，两农民各 +b·m
##   三位 delta 恒为整数、总和恒为 0；不截赔、不抽成。
##   2·base_stake·multiplier 溢出必须在 create 阶段拒绝，不在结算时静默截断。

const SEAT_COUNT := 3
const SIDE_LANDLORD := "landlord"
const SIDE_FARMERS := "farmers"
const MAX_INT64 := 9223372036854775807
const SETTLEMENT_ID_PREFIX := "ddz:"


## 结算参数自检：任何一项无法安全结算都返回错误，由 create 直接拒绝（INVALID_CONFIG）。
static func validate_config(base_stake: int, multiplier_cap: int) -> Dictionary:
	if typeof(base_stake) != TYPE_INT:
		return _error("INVALID_CONFIG", "base_stake 必须是整数")
	if typeof(multiplier_cap) != TYPE_INT:
		return _error("INVALID_CONFIG", "multiplier_cap 必须是整数")
	if base_stake <= 0:
		return _error("INVALID_CONFIG", "base_stake 必须为正整数")
	if multiplier_cap <= 0:
		return _error("INVALID_CONFIG", "multiplier_cap 必须为正整数")
	if base_stake > MAX_INT64 / 2:
		return _error("INVALID_CONFIG", "base_stake 过大：2×base_stake×multiplier 会溢出")
	var per_unit_max := MAX_INT64 / (2 * base_stake)
	if multiplier_cap > per_unit_max:
		return _error(
			"INVALID_CONFIG",
			"结算风险溢出：2×%d×%d 超出安全整数范围（上限倍率 %d）" % [base_stake, multiplier_cap, per_unit_max]
		)
	return {"ok": true, "error": null}


## 倍率：先乘叫分再连续 ×2，最后夹到 cap。不依赖 2^exponent 的浮点或溢出值。
static func multiplier(bid: int, bombs: int, rocket: int, spring: bool, anti_spring: bool, cap: int) -> int:
	var base := bid
	if base < 1:
		base = 1
	if cap < 1:
		cap = 1
	var steps := bombs + rocket
	if spring or anti_spring:
		steps += 1
	if steps < 0:
		steps = 0
	var value := base
	var done := 0
	while done < steps:
		if value >= cap:
			break
		if value > MAX_INT64 / 2:
			value = cap
			break
		value *= 2
		done += 1
	if value > cap:
		value = cap
	if value < 1:
		value = 1
	return value


static func breakdown(bid: int, bombs: int, rocket: int, spring: bool, anti_spring: bool, cap: int) -> Dictionary:
	return {
		"bid": bid,
		"bombs": bombs,
		"rocket": rocket,
		"spring": spring,
		"anti_spring": anti_spring,
		"cap": cap,
	}


## 终局结算字典（CONTRACT.md §7 键名逐字）。
## multiplier_value 已含 bid，调用方不得再乘一次。
static func compute(
	round_id: String,
	winner_side: String,
	landlord_seat: int,
	base_stake: int,
	bid_score: int,
	multiplier_value: int,
	breakdown_value: Dictionary
) -> Dictionary:
	var unit := base_stake * multiplier_value
	var sign_value := 1
	if winner_side == SIDE_FARMERS:
		sign_value = -1
	var deltas: Array = [0, 0, 0]
	if landlord_seat >= 0 and landlord_seat < SEAT_COUNT:
		deltas[landlord_seat] = sign_value * 2 * unit
		for seat in range(SEAT_COUNT):
			if seat != landlord_seat:
				deltas[seat] = -sign_value * unit
	return {
		"settlement_id": SETTLEMENT_ID_PREFIX + round_id,
		"round_id": round_id,
		"winner_side": winner_side,
		"landlord_seat": landlord_seat,
		"base_stake": base_stake,
		"bid_score": bid_score,
		"multiplier": multiplier_value,
		"multiplier_breakdown": breakdown_value.duplicate(true),
		"seat_deltas": deltas,
		"completed": true,
	}


## 内部不变量：零和。仅用于自测与结算后自校验，不作为对外错误通道。
static func is_zero_sum(seat_deltas: Array) -> bool:
	if seat_deltas.size() != SEAT_COUNT:
		return false
	var total := 0
	for delta in seat_deltas:
		if typeof(delta) != TYPE_INT:
			return false
		total += int(delta)
	return total == 0


static func _error(code: String, message: String) -> Dictionary:
	return {"ok": false, "error": {"code": code, "message": message}}
