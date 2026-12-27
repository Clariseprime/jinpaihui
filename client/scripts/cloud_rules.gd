extends RefCounted

static func integer(v: Variant) -> bool:
	return (v is float or v is int) and v >= 0 and v <= 9007199254740991 and int(v) == v

static func newer(remote: String, local: String) -> bool:
	var a := remote.trim_prefix("v").split(".")
	var b := local.trim_prefix("v").split(".")
	for part in a + b:
		if not part.is_valid_int() or int(part) < 0:
			return false
	for i in maxi(a.size(), b.size()):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false

# 无时区按 UTC 处理，支持小数秒与时差。
static func timestamp(s: String) -> float:
	var hit := RegEx.create_from_string("^(\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2})(\\.\\d+)?(Z|([+-])(\\d{2}):?(\\d{2}))?$").search(s)
	if not hit:
		return -INF
	var base := hit.get_string(1)
	var utc := Time.get_unix_time_from_datetime_string(base)
	if Time.get_datetime_string_from_unix_time(utc) != base:
		return -INF
	var h := int(hit.get_string(5))
	var m := int(hit.get_string(6))
	if h > 23 or m > 59:
		return -INF
	return utc + float("0" + hit.get_string(2)) - (h * 3600 + m * 60) * (-1 if hit.get_string(4) == "-" else 1)

static func active(rows: Array, now: float) -> Array:
	var valid := []
	var seen := {}
	for row in rows:
		if not row is Dictionary or not (row.get("id") is String or integer(row.get("id"))):
			continue
		var key := str(row.id)
		var start := timestamp(str(row.get("start","")))
		var end := timestamp(str(row.get("end","")))
		if key != "" and not seen.has(key) and is_finite(start) and start <= now and now < end:
			seen[key] = true
			valid.append(row)
	return valid

static func reward(row: Dictionary) -> int:
	var amount: Variant = row.get("reward")
	if amount is Dictionary:
		amount = amount.get("balance", amount.get("coins"))
	return int(amount) if integer(amount) else 0

# 保留本地牌局及交易流水，只合并筹码和活动凭证。
static func merge(local: Dictionary, remote: Dictionary) -> Dictionary:
	var result := local.duplicate(true)
	result.balance = maxi(int(local.balance), int(remote.balance))
	result.claimed = local.get("claimed", []).duplicate()
	for id in remote.get("claimed", []):
		if str(id) not in result.claimed:
			result.claimed.append(str(id))
	return result

# 排除存档时间，统一 JSON 数值类型。
static func digest(data: Dictionary) -> String:
	var copy := data.duplicate()
	copy.erase("saved_at")
	return JSON.stringify(JSON.parse_string(JSON.stringify(copy,"",true,true)),"",true,true).sha256_text()
