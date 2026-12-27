extends RefCounted

const Growth = preload("res://scripts/identity_growth.gd")

static func valid_slots(data: Dictionary) -> bool:
	var saved_pity: Variant = data.get("slots_pity", [0, 0, 0, 0])
	if not saved_pity is Array or saved_pity.size() != 4:
		return false
	var slot_rules = preload("res://scripts/slots_session.gd")
	var high: Variant = data.get("slots_high", slot_rules.empty_high())
	if not high is Array or high.size() != 4:
		return false
	for tier in 4:
		if not high[tier] is Array or high[tier].size() != slot_rules.HIGH_STEPS.size():
			return false
		for counter: Variant in high[tier]:
			if not (counter is int or counter is float) or not (counter >= 0 and counter <= Growth.MAX_INTEGER and float(counter) == floorf(float(counter))):
				return false
		var amount: Variant = saved_pity[tier]
		if not (amount is int or amount is float) or not is_finite(float(amount)) or amount < 0 or amount != floorf(float(amount)) or amount >= slot_rules.pity_target(tier, 2):
			return false
	return preload("res://scripts/slots_session.gd").valid_saved_records(data)

static func valid_landlord(data: Dictionary) -> bool:
	if not preload("res://scripts/doudizhu_model.gd").valid_state(data.get("doudizhu_state", {})):
		return false
	var accounts: Variant = data.get("doudizhu_npc_accounts", {})
	if not accounts is Dictionary:
		return false
	for key in accounts:
		if not preload("res://scripts/doudizhu_npcs.gd").valid_key(key):
			return false
		var amount: Variant = accounts[key]
		if not (amount is int or amount is float) or not is_finite(float(amount)) or amount < 0 or amount != floorf(float(amount)):
			return false
	for key in data.get("doudizhu_state", {}).get("npc_seats", []):
		if not accounts.has(key):
			return false
	if data.has("doudizhu_cash_banks"):
		var cash_banks: Variant=data.doudizhu_cash_banks
		if not cash_banks is Dictionary: return false
		for id in ["luo","shen"]:
			var amount: Variant=cash_banks.get(id)
			if not (amount is int or amount is float) or float(amount)!=float(int(amount)) or int(amount)<0: return false
	return true
