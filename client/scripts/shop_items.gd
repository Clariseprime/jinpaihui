extends RefCounted

const DAYS := [1, 3, 7]
const COUNTER_DAILY := [120, 600, 3000, 24000]
const MAGNET_PRICES := [2400, 9600, 38400, 192000]
const SECONDS_PER_DAY := 86400
const SALON_PRICE := 648
const SALON_NAMES := {
	"felt":["湖蓝经典","碧玉云纹","绯红金蔓","紫夜星轨"],
	"vista":["随身份变化","江南灯影","落日海湾","雪山极光"]
}

static func counter_price(tier: int, days: int) -> int:
	return DAYS[days] * COUNTER_DAILY[tier]

static func read_inventory(value: Variant) -> Dictionary:
	var inventory := {"counter_until": [0, 0, 0, 0], "magnets": [0, 0, 0, 0]}
	for kind in SALON_NAMES:
		var owned := [0]
		var raw: Variant=value.get(kind,{}) if value is Dictionary else {}
		var equipped := 0
		if raw is Dictionary and raw.get("owned") is Array:
			for id in raw.owned:
				if not (id is int or id is float): continue
				var index := count(id)
				if index==id and index>0 and index<SALON_NAMES[kind].size() and index not in owned:
					owned.append(index)
			var choice := count(raw.get("equipped"))
			if choice in owned: equipped=choice
		inventory[kind]={"owned":owned,"equipped":equipped}
	if value is Dictionary:
		var magnets: Variant = value.get("magnets")
		if magnets is Array:
			for tier in mini(magnets.size(), MAGNET_PRICES.size()):
				inventory.magnets[tier] = count(magnets[tier])
		else:
			inventory.magnets[0] = count(magnets)
		var dates: Variant = value.get("counter_until")
		if dates is Array:
			for tier in mini(dates.size(), COUNTER_DAILY.size()):
				inventory.counter_until[tier] = count(dates[tier])
	return inventory

static func count(value: Variant) -> int:
	if (value is int or value is float) and value >= 0 and value <= 9007199254740991:
		return int(value)
	return 0
