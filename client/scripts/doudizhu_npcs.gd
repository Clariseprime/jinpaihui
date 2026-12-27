extends RefCounted

const IDS := [1, 2, 3, 4, 5, 6, 7, 9, 11, 13, 15, 17, 19]
const NAMES := ["宋晚棠", "洛川", "林知月", "周伯言", "苏曼青", "顾辰", "沈知夏", "乔安娜", "艾琳", "娜迪娅", "许静宜", "唐若兰", "温明珠"]
const MALE := [2, 4, 6]
const LEGACY := ["luo", "shen"]

static func avatar(key: String) -> int:
	if key in LEGACY:
		return 2 if key == "luo" else 7
	return key.get_slice(":", 0).to_int()

static func nickname(key: String) -> String:
	var index := IDS.find(avatar(key))
	return NAMES[index] if index >= 0 else "对手"

static func seat_key(state: Dictionary, index: int) -> String:
	return state.get("npc_seats", LEGACY)[index]

static func valid_key(key: Variant) -> bool:
	if not key is String or key.get_slice_count(":") != 2:
		return false
	var generation: String = key.get_slice(":", 1)
	return avatar(key) in IDS and generation.is_valid_int() and int(generation) >= 0

static func draw(accounts: Dictionary, tier: int, rng: RandomNumberGenerator, reserve: int = 0) -> Array[String]:
	var candidates: Array[String] = []
	for id in IDS:
		var key := "%d:0" % id
		while accounts.has(key) and int(accounts[key]) == 0:
			var next := int(key.get_slice(":", 1)) + 1
			var fresh := "%d:%d" % [id, next]
			if not accounts.has(fresh):
				break
			key = fresh
		if not accounts.has(key) or int(accounts[key]) > 0:
			candidates.append(key)
	# Reuse a portrait under a fresh account only if too few solvent identities remain.
	if candidates.size() < 2:
		for id in IDS:
			if candidates.any(func(key): return avatar(key) == id):
				continue
			var generation := 1
			while accounts.has("%d:%d" % [id, generation]):
				generation += 1
			candidates.append("%d:%d" % [id, generation])
	var min_cash: int = [1600, 3200, 6400, 1600][tier]
	var max_cash: int = [6000, 12000, 24000, 32000][tier]
	min_cash = maxi(min_cash, reserve)
	max_cash = maxi(max_cash, reserve * 2)
	var seats: Array[String] = []
	for i in 2:
		var weights := PackedFloat32Array()
		for key in candidates:
			weights.append(1.0 if avatar(key) in MALE else 1.35)
		var index := rng.rand_weighted(weights)
		var key: String = candidates.pop_at(index)
		var existing := int(accounts.get(key, rng.randi_range(min_cash, max_cash)))
		var drift := rng.randi_range(-int(max_cash / 6.0), int(max_cash / 6.0))
		accounts[key] = clampi(existing + drift, min_cash, maxi(max_cash, existing))
		seats.append(key)
	return seats
