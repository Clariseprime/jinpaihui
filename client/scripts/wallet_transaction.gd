extends RefCounted

# Caller validates domain rules and supplies replacement values, never live mutations.
# Keep original typed collections intact until the single durable write succeeds.
const FIELDS := [&"claimed", &"balance", &"cash_balance", &"diamond_balance", &"exchange_history",
	&"exchange_revision", &"shop_inventory", &"owned_card_themes", &"unlocked_characters",
	&"slots_high", &"slots_pity", &"slots_pending", &"slots_last", &"player_profile",
	&"activity_progress", &"dice_state", &"npc_banks", &"doudizhu_npc_accounts"]
const LIMIT := preload("res://scripts/identity_growth.gd").MAX_INTEGER

static func commit(wallet: Node, changes: Dictionary) -> bool:
	if not apply(wallet, changes):
		return false
	wallet.changed.emit()
	return true

# Game sessions publish their own signals after updating phase and presentation state.
static func settle(wallet: Node, changes: Dictionary, event_count: int) -> bool:
	if apply(wallet, changes):
		return true
	wallet.pending_activity_events.resize(event_count)
	return false

static func apply(wallet: Node, changes: Dictionary) -> bool:
	if changes.is_empty() or wallet.has_meta(&"cloud_reward_lock") or wallet.get_meta(&"wallet_committing", false):
		return false
	var previous := {}
	for key in changes:
		if not key in FIELDS:
			return false
		previous[key] = wallet.get(key)
		if typeof(previous[key]) != typeof(changes[key]):
			return false
		if changes[key] is int and (changes[key] < 0 or changes[key] > LIMIT):
			return false
	for key in changes:
		wallet.set(key, changes[key])
	if persist(wallet):
		return true
	for key in previous:
		wallet.set(key, previous[key])
	return false

# Complex rounds retain their own rollback snapshots (shoe, AI and auction state).
static func persist(wallet: Node) -> bool:
	if wallet.get_meta(&"wallet_committing", false):
		return false
	if not wallet.persistence:
		return true
	wallet.set_meta(&"wallet_committing", true)
	var ok: bool = wallet.save_state()
	wallet.remove_meta(&"wallet_committing")
	return ok
