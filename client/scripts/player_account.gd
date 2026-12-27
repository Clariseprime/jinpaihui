@abstract
extends Node

# The concrete session supplies its own round fields and legacy restore contract.
@abstract func game_snapshot() -> Dictionary
@abstract func valid_game_record(data: Dictionary, saved_tier: int) -> bool
@abstract func restore_game_record(data: Dictionary, saved_tier: int) -> void
const Commerce := preload("res://scripts/account_commerce.gd")
const Rewards := preload("res://scripts/account_rewards.gd")
const Records := preload("res://scripts/side_game_records.gd")


const Store := preload("res://scripts/account_store.gd")
const Transaction := preload("res://scripts/wallet_transaction.gd")
signal live_saved(data: Dictionary)
var claimed: Array = []
signal items_acquired(entries: Array)
signal changed
signal feedback(message: String)

const SavePaths = preload("res://scripts/save_paths.gd")
const SAVE_PATH := SavePaths.LEGACY_LIVE
const Profile = preload("res://scripts/player_profile.gd")
const Growth = preload("res://scripts/identity_growth.gd")
var player_profile: Dictionary = Profile.fresh()
const START_BALANCE := 12000
var balance := START_BALANCE
var cash_balance := 0
var diamond_balance := 0
var diamond_grant_20261118 := false
var diamond_grant_20261119 := false
var diamond_grant_20261119_second := false
var exchange_revision := 0
var exchange_history: Array = []
var doudizhu_npc_accounts: Dictionary = {}
var doudizhu_cash_banks := {"luo":30000,"shen":24000}
var slots_high: Array = preload("res://scripts/slots_session.gd").empty_high()
var slots_pity: Array = [0, 0, 0, 0]
var slots_pending: Dictionary = {}
var slots_last: Dictionary = {}
var dice_state: Dictionary = {}
var doudizhu_state: Dictionary = {}
var muted := false
var ui_style := "velvet"
var graphics_quality := "high"
var graphics_options: Dictionary = {"msaa": 2, "sharpen": 0.0, "saturation": 1.0}
const Tasks = preload("res://scripts/daily_tasks.gd")
const Activities = preload("res://scripts/activity_progress.gd")
var activity_cycles: Dictionary = {} # Isolated review can override the production schedule.
var activity_progress: Dictionary = {}
var identity_profile: Dictionary = Growth.fresh()
var tutorial_progress := {"step": 0, "skipped": false, "version_seen": false}
var cash_recovery_date := ""
const CASH_RECOVERY_TARGET := 800
const CASH_RECOVERY_LIMIT := 5
var cash_recovery_count := 0
var pending_activity_events: Array[Dictionary] = []
signal achievements_earned(entries: Array)
signal currency_rewarded(currency: String, amount: int)
var persistence := true
var last_second := -1
var recovery_message := ""
const Gifts := preload("res://scripts/device_gifts.gd")
var gift_receipts: Dictionary = {}
var gift_directory := ""
var storage_path := SAVE_PATH
var manual_storage_path := SavePaths.LEGACY_MANUAL
var save_location_fallback := false
const DISPLAY_MODES := ["windowed", "fullscreen", "borderless"]
var display_mode := "windowed"
const CharacterCatalog := preload("res://scripts/character_catalog.gd")
const CHARACTER_PRICES := CharacterCatalog.PRICES
const FREE_CHARACTER := CharacterCatalog.FREE_ID
var selected_character := FREE_CHARACTER
const Items = preload("res://scripts/shop_items.gd")
const Decks = preload("res://scripts/card_themes.gd")
var card_theme := 0
var owned_card_themes: Array[int] = []
var tutorial_bundle_claimed := false
var shop_inventory := Items.read_inventory(null)
var unlocked_characters: Array[int] = [FREE_CHARACTER]
var save_blocked := false
var loaded_from_backup := false
var last_save_warning := -10000

func exchange_offer(kind: String, tier: int, revision: int) -> String:
	return Commerce.exchange_offer(self, kind, tier, revision)

func purchase_character(index: int) -> String:
	return Commerce.purchase_character(self, index)

func buy_card_theme(index: int) -> String:
	return Commerce.buy_card_theme(self, index)

func buy_shop_item(duration_index: int) -> String:
	return Commerce.buy_shop_item(self, duration_index)

func snapshot() -> Dictionary:
	var data := game_snapshot()
	data["claimed"] = claimed.duplicate()
	data["gift_receipts"] = gift_receipts.duplicate()
	data["slots_high"] = slots_high.duplicate(true)
	data["slots_pity"] = slots_pity.duplicate()
	data["display_mode"] = display_mode
	data["selected_character"] = selected_character
	data["unlocked_characters"] = unlocked_characters.duplicate()
	data["card_theme"] = card_theme
	data["owned_card_themes"] = owned_card_themes.duplicate()
	data["tutorial_bundle_claimed"] = tutorial_bundle_claimed
	data["shop_inventory"] = shop_inventory.duplicate(true)
	data["fullscreen_preference"] = display_mode == "fullscreen"
	data["diamond_balance"] = diamond_balance
	data["diamond_grant_20261118"] = diamond_grant_20261118
	data["diamond_grant_20261119"] = diamond_grant_20261119
	data["diamond_grant_20261119_second"] = diamond_grant_20261119_second
	data["exchange_revision"] = exchange_revision
	data["exchange_history"] = exchange_history.duplicate(true)
	data["dice_state"] = dice_state.duplicate(true)
	data["doudizhu_state"] = doudizhu_state.duplicate(true)
	data["doudizhu_cash_banks"] = doudizhu_cash_banks.duplicate()
	data["doudizhu_npc_accounts"] = doudizhu_npc_accounts.duplicate()
	data["player_profile"] = player_profile.duplicate(true)
	data["activity_progress"] = activity_progress.duplicate(true)
	data["identity_profile"] = identity_profile.duplicate(true)
	data["tutorial_progress"] = tutorial_progress.duplicate()
	data["cash_recovery_date"] = cash_recovery_date
	data["cash_recovery_count"] = cash_recovery_count
	return data

func activity_cycles_at(at: float) -> Dictionary:
	if not activity_cycles.is_empty() or not persistence:
		return activity_cycles
	return Activities.daily_cycles(at)

func queue_activity_settlement(game: String, round_id: String, facts: Array, tier: int, wager: int = 0, base_stake: int = 0) -> void:
	if not persistence:
		return
	var tags := facts.duplicate()
	if tier == 1:
		tags.append("tier_mid")
	elif tier >= 2:
		tags.append("tier_high")
	if tier == 3:
		tags.append("tier_top")
	pending_activity_events.append({"game": game, "id": round_id, "facts": tags, "at": Time.get_unix_time_from_system(), "tier": maxi(0, tier), "wager": wager, "base_stake": base_stake})

func snapshot_for_save() -> Dictionary:
	var data := snapshot()
	for event in pending_activity_events:
		var proposal := Growth.propose(data, {"type":"settlement", "player":true, "completed":true, "game":event.game, "event_id":event.game + ":" + event.id, "tier":event.tier, "wager":event.wager, "base_stake":event.base_stake}, Growth.POLICY)
		if proposal.ok:
			data = proposal.snapshot
			Profile.bump(data.player_profile, "tier%d" % event.tier)
			Profile.bump(data.player_profile, "%s%d" % [event.game, event.tier])
			for fact in event.facts:
				if fact in ["leopard", "dice_small", "dice_big"]: Profile.bump(data.player_profile, fact)
			if int(data.tutorial_progress.step) == 3 and not data.tutorial_progress.skipped:
				data.tutorial_progress.step = 4
		Activities.add_event(data.activity_progress, activity_cycles_at(event.at), event.game, event.id, event.facts, event.at)
		Tasks.add_event(data.activity_progress, event.game, event.id, event.at)
	return data

func save_state() -> bool:
	if save_blocked or has_meta(&"cloud_reward_lock"):
		return false
	var data := snapshot_for_save()
	var growth_cash := maxi(0, int(data.cash_balance) - cash_balance)
	var growth_chips := maxi(0, int(data.balance) - balance)
	var earned := []
	if not pending_activity_events.is_empty():
		earned = Profile.pay_achievements(data, pending_activity_events.back().at)
	if not write_live_snapshot(data):
		return false
	var previous_notice := str(identity_profile.notice)
	identity_profile = data.identity_profile
	tutorial_progress = data.tutorial_progress
	player_profile = data.player_profile
	cash_balance = int(data.cash_balance)
	balance = int(data.balance)
	if not pending_activity_events.is_empty():
		activity_progress = data.activity_progress
		pending_activity_events.clear()
	if not earned.is_empty():
		achievements_earned.emit(earned)
	if growth_cash > 0:
		currency_rewarded.emit("cash", growth_cash)
	if growth_chips > 0:
		currency_rewarded.emit("chips", growth_chips)
	if identity_profile.notice != previous_notice:
		match identity_profile.notice:
			"reminder": feedback.emit("近期多在低阶段对局，欢迎回到当前身份的场次")
			"review": feedback.emit("当前身份正在复核，可回本阶段完成有效对局")
			"demoted": feedback.emit("身份已下调一级，历史最高身份与余额已保留")
	return true

func save_tutorial_progress(step: int, skipped: bool, version_seen: bool) -> bool:
	if save_blocked:
		return false
	var previous := tutorial_progress
	var grant: bool = int(previous.step) == 8 and step == 9 and not skipped and not previous.skipped and not tutorial_bundle_claimed
	var inventory_before := shop_inventory.duplicate(true)
	var decks_before := owned_card_themes.duplicate()
	var chips_before := balance
	var tier := int(identity_profile.current)
	tutorial_progress = {"step": clampi(step, 0, 9), "skipped": skipped, "version_seen": version_seen}
	if grant:
		tutorial_bundle_claimed = true
		if 0 not in owned_card_themes:
			owned_card_themes.append(0)
		var start := maxi(int(shop_inventory.counter_until[tier]), int(Time.get_unix_time_from_system()))
		shop_inventory.counter_until[tier] = start + 3 * Items.SECONDS_PER_DAY
		shop_inventory.magnets[tier] += 1
		balance += mini(4888, Growth.MAX_INTEGER - balance)
	if persistence and not save_state():
		tutorial_progress = previous
		shop_inventory = inventory_before
		owned_card_themes = decks_before
		balance = chips_before
		if grant:
			tutorial_bundle_claimed = false
		return false
	if grant:
		changed.emit()
		items_acquired.emit([
			{"name": "经典牌组", "icon": "res://assets/doudizhu/card_back_lake.png"},
			{"name": "记牌器 · 3 天", "icon": "res://assets/shop/item_card_counter.svg"},
			{"name": "王炸磁铁 ×1", "icon": "res://assets/shop/item_rocket_magnet.svg"},
			{"name": "%s 筹码" % preload("res://scripts/amount_format.gd").number(balance - chips_before), "icon": "res://assets/ui/currency_chips_v2.png"},
		])
	return true


func select_character(index: int) -> bool:
	if index < 0 or index >= CHARACTER_PRICES.size():
		return false
	if index not in unlocked_characters:
		return false
	var previous := selected_character
	selected_character = index
	if persistence and not save_state():
		selected_character = previous
		return false
	changed.emit()
	return true

func counter_expiry(table_tier_index: int) -> int:
	var minimum := maxi(table_tier_index, int(identity_profile.current))
	var expiry := 0
	for tier in range(minimum, Items.COUNTER_DAILY.size()):
		expiry = maxi(expiry, int(shop_inventory.counter_until[tier]))
	return expiry

func select_card_theme(index: int) -> bool:
	if index not in owned_card_themes or save_blocked:
		return false
	if card_theme == index:
		return true
	var previous := card_theme
	card_theme = index
	if persistence and not save_state():
		card_theme = previous
		return false
	changed.emit()
	return true

func magnet_stock() -> int:
	return int(shop_inventory.magnets[int(identity_profile.current)])

func apply_identity() -> Dictionary:
	if not persistence or save_blocked or not pending_activity_events.is_empty():
		return {"ok":false, "reason":"save_failed"}
	var proposal := Growth.commit(snapshot(), {"type":"apply"}, Growth.POLICY, write_live_snapshot)
	if proposal.ok:
		identity_profile = proposal.snapshot.identity_profile
		changed.emit()
	return proposal

func tier_unlocked(tier: int) -> bool:
	return not persistence or tier <= int(identity_profile.current)

func cash_recovery_status(now: float = -1.0) -> Dictionary:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var today := Time.get_date_string_from_unix_time(int(now) + 8 * 3600)
	var total_left := maxi(0, CASH_RECOVERY_LIMIT - cash_recovery_count)
	var daily_left := int(cash_recovery_date != today and total_left > 0)
	var amount := maxi(0, CASH_RECOVERY_TARGET - cash_balance)
	return {
		"date": today,
		"amount": amount,
		"target": CASH_RECOVERY_TARGET,
		"daily_left": daily_left,
		"total_left": total_left,
		"total_limit": CASH_RECOVERY_LIMIT,
		"available": persistence and not save_blocked and amount > 0 and daily_left > 0,
	}

func claim_cash_recovery() -> Dictionary:
	var offer := cash_recovery_status()
	if not bool(offer.available):
		return {"ok":false, "reason":"unavailable"}
	var previous_balance := cash_balance
	var previous_date := cash_recovery_date
	var previous_count := cash_recovery_count
	var amount := int(offer.amount)
	cash_balance = CASH_RECOVERY_TARGET
	cash_recovery_date = String(offer.date)
	cash_recovery_count += 1
	if not save_state():
		cash_balance = previous_balance
		cash_recovery_date = previous_date
		cash_recovery_count = previous_count
		return {"ok":false, "reason":"save_failed"}
	changed.emit()
	currency_rewarded.emit("cash", amount)
	return {"ok":true, "amount":amount}

func activity_reward_counts() -> Array[int]:
	return Rewards.activity_reward_counts(self)

func daily_reward_count() -> int:
	return Rewards.daily_reward_count(self)

func claim_activity_stage(index: int, stage_index: int) -> String:
	return Rewards.claim_activity_stage(self, index, stage_index)

func claim_daily_task(index: int, milestone: bool, expected_cycle: String) -> String:
	return Rewards.claim_daily_task(self, index, milestone, expected_cycle)

func claim_all_daily_tasks(expected_cycle: String) -> Dictionary:
	return Rewards.claim_all_daily_tasks(self, expected_cycle)

func save_manual_slot() -> bool:
	return persistence and not save_blocked and not has_meta(&"cloud_reward_lock") and write_snapshot(manual_storage_path, snapshot_for_save())

func manual_snapshot() -> Dictionary:
	return Store.first_valid(manual_storage_path, _valid_manual_snapshot).get("data", {})

func _valid_manual_snapshot(candidate: Dictionary) -> bool:
	var verifier := get_script().new() as Node
	var valid: bool = verifier.restore(candidate)
	verifier.free()
	return valid

func load_manual_slot() -> bool:
	if not persistence or has_meta(&"cloud_reward_lock"): return false
	var candidate := manual_snapshot()
	if candidate.is_empty(): return false
	# Keep the complete live ledger and in-flight rounds together when the autosave is healthy.
	if not save_blocked:
		var live := snapshot()
		for key in ["graphics_options", "graphics_quality", "muted", "ui_style"]:
			if candidate.has(key):
				live[key] = candidate[key]
		live.display_mode = saved_display_mode(candidate)
		live.fullscreen_preference = live.display_mode == "fullscreen"
		candidate = live
	candidate["diamond_grant_20261118"] = diamond_grant_20261118 or candidate.get("diamond_grant_20261118",false)==true
	candidate["diamond_grant_20261119"] = diamond_grant_20261119 or candidate.get("diamond_grant_20261119",false)==true
	candidate["diamond_grant_20261119_second"] = diamond_grant_20261119_second or candidate.get("diamond_grant_20261119_second",false)==true
	return write_live_snapshot(candidate)

func write_live_snapshot(data: Dictionary) -> bool:
	if has_meta(&"cloud_reward_lock"):
		return false
	if not write_snapshot(storage_path, data, loaded_from_backup or save_blocked):
		return false
	loaded_from_backup = false
	live_saved.emit(data)
	return true

static func write_snapshot(path: String, data: Dictionary, preserve_backup: bool = false) -> bool:
	return Store.write(path, data, preserve_backup)

func set_avatar(id: int) -> bool:
	if id not in Profile.AVATAR_IDS:
		return false
	return update_identity("avatar", id)

func equip_title(title: String) -> bool:
	if not Profile.title_unlocked(player_profile, title):
		return false
	return update_identity("title", title)

func complete_welcome(nickname: String) -> String:
	var chosen := nickname.strip_edges()
	if not Profile.valid_nickname(chosen): return "请输入1—12个可显示字符，请勿包含换行或隐藏字符"
	if save_blocked: return "当前存档无法写入，请先恢复有效存档"
	if player_profile.get("welcome_complete", false): return ""
	var previous := player_profile.duplicate(true)
	player_profile["nickname"] = chosen
	player_profile["welcome_complete"] = true
	if persistence and not save_state():
		player_profile = previous
		return "名字未能保存，请重试；你的资料没有被改动"
	changed.emit()
	return ""

func update_identity(field: String, value: Variant) -> bool:
	var previous: Variant = player_profile[field]
	player_profile[field] = value
	if persistence and not save_state():
		player_profile[field] = previous
		feedback.emit("保存失败，请稍后重试")
		return false
	changed.emit()
	return true

func claim_achievement(id: String) -> bool:
	var amount: int = Profile.reward(player_profile, id)
	if amount <= 0:
		return false
	if amount > Growth.MAX_INTEGER - balance or amount > Growth.MAX_INTEGER - int(player_profile.reward_total):
		feedback.emit("奖励超过余额或累计领奖上限")
		return false
	player_profile.achievements[id].claimed = true
	player_profile.reward_total += amount
	balance += amount
	if persistence and not save_state():
		balance -= amount
		player_profile.reward_total -= amount
		player_profile.achievements[id].claimed = false
		feedback.emit("保存失败，奖励未领取，请重试")
		return false
	changed.emit()
	currency_rewarded.emit("chips", amount)
	feedback.emit("已领取 %s 筹码" % amount)
	return true

func prepare_storage() -> void:
	if has_meta(&"account_storage_prepared"):
		return
	set_meta(&"account_storage_prepared",true)
	add_to_group("card_theme_wallet")
	if persistence and storage_path == SAVE_PATH and manual_storage_path == SavePaths.LEGACY_MANUAL and not OS.has_feature("editor"):
		var directory := "user://save" if OS.has_feature("android") else SavePaths.install_root(OS.get_executable_path()).path_join("save")
		if SavePaths.prepare(directory, SAVE_PATH, SavePaths.LEGACY_MANUAL):
			storage_path = directory.path_join(SavePaths.LIVE_FILE)
			manual_storage_path = directory.path_join(SavePaths.MANUAL_FILE)
		else:
			save_location_fallback = true

func load_state() -> bool:
	var record := Store.first_valid(storage_path, restore)
	if record.is_empty():
		return false
	loaded_from_backup = record.backup
	return true

static func saved_display_mode(data: Dictionary) -> String:
	var mode: Variant = data.get("display_mode")
	if mode in DISPLAY_MODES:
		return mode
	return "fullscreen" if data.get("fullscreen_preference", false) == true else "windowed"

static func valid_saved_tier(value: Variant) -> bool:
	return (value is int or value is float) and value>=-1 and value<=3 and float(value)==float(int(value))

func restore(data: Dictionary) -> bool:
	var cloud_ids: Variant = data.get("claimed", [])
	if not cloud_ids is Array: return false
	for receipt in cloud_ids:
		if not (receipt is String or receipt is int or receipt is float): return false
	var saved_character: Variant = data.get("selected_character", FREE_CHARACTER)
	if not (saved_character is int or saved_character is float) or int(saved_character) < 0 or int(saved_character) >= CHARACTER_PRICES.size() or float(saved_character) != float(int(saved_character)):
		return false
	var restored_characters: Array[int] = []
	var saved_characters: Variant = data.get("unlocked_characters", [int(saved_character)])
	if not saved_characters is Array:
		return false
	for character_id in saved_characters:
		if not (character_id is int or character_id is float) or int(character_id) < 0 or int(character_id) >= CHARACTER_PRICES.size() or float(character_id) != float(int(character_id)) or int(character_id) in restored_characters:
			return false
		restored_characters.append(int(character_id))
	if FREE_CHARACTER not in restored_characters:
		restored_characters.append(FREE_CHARACTER)
	if int(saved_character) not in restored_characters:
		return false
	if data.has("identity_profile") and (not data.identity_profile is Dictionary or not Growth.valid(data.identity_profile)):
		return false
	var receipts: Variant = data.get("gift_receipts", {})
	if not receipts is Dictionary:
		return false
	if not Records.valid_slots(data):
		return false
	var saved_pity: Array = data.get("slots_pity", [0, 0, 0, 0])
	var high: Array = data.get("slots_high", preload("res://scripts/slots_session.gd").empty_high())
	if not Activities.valid(data.get("activity_progress", {})):
		return false
	var saved_tier: Variant=data.get("table_tier",-1)
	if not valid_saved_tier(saved_tier): return false
	for field in ["diamond_balance", "exchange_revision"]:
		var value: Variant = data.get(field, 0)
		if not (value is int or value is float) or not (value >= 0 and value <= Growth.MAX_INTEGER and float(value) == float(int(value))):
			return false
	var history: Variant = data.get("exchange_history", [])
	if not history is Array or history.size() > 100:
		return false
	var last_id: int = int(data.get("exchange_revision", 0)) - history.size()
	if last_id < 0:
		return false
	for row in history:
		last_id += 1
		if not row is Dictionary or not row.has_all(["id", "kind", "tier", "cost", "amount", "at"]):
			return false
		if row.id != last_id or row.kind not in ["chips", "cash"] or not valid_saved_tier(row.tier) or int(row.tier)<0:
			return false
	if not Records.valid_landlord(data):
		return false
	var accounts: Dictionary = data.get("doudizhu_npc_accounts", {})
	if not preload("res://scripts/dice_session.gd").valid_state(data.get("dice_state", {})):
		return false
	var upgraded_profile: Variant = Profile.upgrade(data.get("player_profile", Profile.fresh()))
	if not data.has("player_profile") and upgraded_profile is Dictionary:
		upgraded_profile["welcome_complete"] = true
	if not Profile.valid(upgraded_profile):
		return false
	if data.get("version", 0) != 1 or not Growth.integer(data.get("balance")):
		return false
	if not valid_game_record(data, int(saved_tier)):
		return false
	# Do not touch live state until all game and account validators have succeeded.
	restore_game_record(data, int(saved_tier))
	for key in ["balance", "cash_balance", "muted", "slots_pending", "slots_last", "dice_state", "doudizhu_state"]:
		if data.has(key):
			set(key, data[key])
	diamond_grant_20261118 = data.get("diamond_grant_20261118", false) == true
	diamond_grant_20261119 = data.get("diamond_grant_20261119", false) == true
	diamond_grant_20261119_second = data.get("diamond_grant_20261119_second", false) == true
	display_mode = saved_display_mode(data)
	selected_character = int(saved_character)
	unlocked_characters = restored_characters
	shop_inventory = Items.read_inventory(data.get("shop_inventory"))
	card_theme = clampi(Items.count(data.get("card_theme")), 0, Decks.NAMES.size() - 1)
	tutorial_bundle_claimed = data.get("tutorial_bundle_claimed", false) == true
	owned_card_themes.clear()
	var saved_decks: Variant = data.get("owned_card_themes")
	if saved_decks is Array:
		for raw_id in saved_decks:
			if not (raw_id is int or raw_id is float) or raw_id < 0 or raw_id >= Decks.NAMES.size():
				continue
			var index := int(raw_id)
			if index == raw_id and index not in owned_card_themes:
				owned_card_themes.append(index)
	else:
		if card_theme > 0:
			owned_card_themes.append(card_theme)
		var old_guide: Variant = data.get("tutorial_progress")
		if old_guide is Dictionary and old_guide.get("step") == 9 and old_guide.get("skipped") == false:
			owned_card_themes.append(0)
	if card_theme not in owned_card_themes:
		card_theme = 0
	claimed = cloud_ids.map(func(id): return str(id))
	diamond_balance = int(data.get("diamond_balance", 0))
	exchange_revision = int(data.get("exchange_revision", 0))
	exchange_history = history.duplicate(true)
	ui_style = str(data.get("ui_style", "velvet"))
	doudizhu_npc_accounts = {}
	for key in accounts:
		doudizhu_npc_accounts[key] = int(accounts[key])
	doudizhu_cash_banks = data.get("doudizhu_cash_banks", {"luo": 30000, "shen": 24000}).duplicate()
	player_profile = upgraded_profile.duplicate(true)
	activity_progress = data.get("activity_progress", {}).duplicate(true)
	var identity_source := {"cash_balance":cash_balance, "balance":balance, "diamond_balance":diamond_balance, "player_profile":player_profile}
	if data.has("identity_profile"):
		identity_source["identity_profile"] = data.identity_profile
	var migrated := Growth.migrate(identity_source)
	identity_profile = migrated.get("identity_profile", Growth.fresh())
	var guide: Variant = data.get("tutorial_progress", {})
	if guide is Dictionary and Growth.integer(guide.get("step")) and guide.step <= 9 and guide.get("skipped") is bool and guide.get("version_seen") is bool:
		tutorial_progress = {"step": int(guide.step), "skipped": guide.skipped, "version_seen": guide.version_seen}
	else:
		tutorial_progress = {"step": 9, "skipped": false, "version_seen": false}
	cash_recovery_date = str(data.get("cash_recovery_date", ""))
	cash_recovery_count = clampi(int(data.get("cash_recovery_count", 0)), 0, CASH_RECOVERY_LIMIT)
	pending_activity_events.clear()
	gift_receipts = receipts.duplicate()
	slots_high = []
	for counters: Array in high:
		slots_high.append(counters.map(func(amount): return int(amount)))
	slots_pity = saved_pity.map(func(amount): return int(amount))
	if int(player_profile.avatar) not in Profile.AVATAR_IDS:
		player_profile.avatar = 1
	if ui_style not in ["velvet", "coral", "cobalt"]:
		ui_style = "velvet"
	graphics_quality = str(data.get("graphics_quality", "high"))
	if graphics_quality not in ["low", "medium", "high"]:
		graphics_quality = "high"
	var options: Variant = data.get("graphics_options", {})
	graphics_options = {"msaa": 0 if graphics_quality == "low" else 2, "sharpen": 0.0, "saturation": 1.0}
	if options is Dictionary:
		var samples := int(options.get("msaa", graphics_options.msaa))
		graphics_options.msaa = samples if samples in [0, 2, 4, 8] else 2
		graphics_options.sharpen = clampf(float(options.get("sharpen", 0.0)), 0.0, 0.65)
		graphics_options.saturation = clampf(float(options.get("saturation", 1.0)), 0.0, 2.0)
	return true
