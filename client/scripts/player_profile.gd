extends RefCounted

const GAME_NAMES := {"blackjack": "21 点", "dice": "骰子大小", "slots": "老虎机", "doudizhu": "斗地主"}
const AVATAR_IDS := [1, 2, 3, 4, 5, 6, 7, 9, 11, 13, 15, 17, 19]
# id, name, description, reward, title, metric, target
const ChallengeCatalog = preload("res://scripts/achievement_catalog.gd")
const ACHIEVEMENTS = ChallengeCatalog.ENTRIES
const LEGACY_ACHIEVEMENTS := [
	["first", "初次入席", "完成任意一局游戏", 100, "", "participations", 1],
	["all_games", "三场都试过", "三种玩法各完成一次", 200, "全场熟面孔", "games_played", 3],
	["regular", "桌边熟客", "累计完成 50 次游戏参与", 300, "", "participations", 50],
	["veteran", "牌桌常客", "累计完成 200 次游戏参与", 500, "牌桌熟客", "participations", 200],
	["bj_win", "一手拿下", "21 点赢下一手", 100, "", "blackjack.wins", 1],
	["natural", "天生 21", "获得一次天然 21 点", 200, "", "blackjack.naturals", 1],
	["split", "拆牌见效", "分牌后至少赢下一手 · 分牌暂未开放", 200, "", "blackjack.split_wins", 1],
	["bj_master", "21 点老手", "累计赢下 50 手 21 点", 300, "21 点老手", "blackjack.wins", 50],
	["dice_win", "猜中第一次", "骰子大小猜中一次", 100, "", "dice.wins", 1],
	["seven", "和点正中", "四骰正确押中一次和（14点）", 200, "", "dice.sevens", 1],
	["dice_run", "连猜五手", "连续猜中五次", 300, "骰子有眼", "dice.best_streak", 5],
	["dice_master", "大小行家", "累计猜中 50 次", 300, "大小行家", "dice.wins", 50],
	["slot_win", "第一响", "老虎机获得一次派彩", 100, "", "slots.payouts", 1],
	["wild", "百搭成线", "百搭参与中奖 · 当前规则未启用", 200, "", "slots.wilds", 1],
	["scatter", "散彩现身", "触发散彩奖励 · 当前规则未启用", 200, "", "slots.scatters", 1],
	["slot_run", "好运连转", "连续三转获得派彩", 300, "转轮熟客", "slots.best_streak", 3],
	["wild_master", "百搭有缘", "百搭参与中奖 10 次 · 当前规则未启用", 300, "百搭有缘", "slots.wilds", 10],
	["win_run", "连胜不慌", "同一种玩法连续获胜五次", 500, "连胜好手", "best_streak", 5]
]
const ALL_ACHIEVEMENTS := LEGACY_ACHIEVEMENTS + ChallengeCatalog.ARCHIVED_ENTRIES + ChallengeCatalog.RETIRED_ENTRIES + ACHIEVEMENTS

static func fresh() -> Dictionary:
	var games := {}
	for game in GAME_NAMES:
		games[game] = {"count": 0, "wins": 0, "draws": 0, "losses": 0, "streak": 0, "best_streak": 0, "win_streak": 0, "best_win_streak": 0, "wagered": 0, "returned": 0, "naturals": 0, "busts": 0, "split_wins": 0, "sevens": 0, "payouts": 0, "wilds": 0, "scatters": 0, "max_payout": 0, "max_multiple": 0.0}
	games.doudizhu.net = 0
	games.doudizhu.landlord_wins = 0
	games.doudizhu.farmer_wins = 0
	return {"schema": 1, "avatar": 1, "title": "", "nickname":"玩家", "welcome_complete":false, "games": games, "achievements": {}, "recent": [], "reward_total": 0}

static func upgrade(value: Variant) -> Variant:
	if not value is Dictionary or not value.get("games") is Dictionary:
		return value
	var result: Dictionary = value.duplicate(true)
	# Legacy players already have a profile; never force a new-player ceremony on them.
	if not result.has("welcome_complete"):
		result["welcome_complete"] = true
	if not result.has("nickname"):
		result["nickname"] = "玩家"
	if not result.games.has("doudizhu"):
		result.games.doudizhu = fresh().games.doudizhu.duplicate(true)
	if not result.has("feats"):
		result["feats"] = {}
	return result

const MAX_EXACT_INTEGER := 9007199254740991

static func record_doudizhu(profile: Dictionary, event: Dictionary) -> void:
	var stats: Dictionary = profile.games.doudizhu
	var won: bool = int(event.net) > 0
	stats.count += 1
	stats.wins += 1 if won else 0
	stats.losses += 0 if won else 1
	stats.net = clampi(int(stats.net) + int(event.net), -MAX_EXACT_INTEGER, MAX_EXACT_INTEGER)
	stats.streak = int(stats.streak) + 1 if won else 0
	stats.win_streak = stats.streak
	stats.best_streak = maxi(int(stats.best_streak), int(stats.streak))
	stats.best_win_streak = stats.best_streak
	stats.landlord_wins += 1 if won and event.role == "landlord" else 0
	stats.farmer_wins += 1 if won and event.role == "farmer" else 0
	if won and event.get("spring", false): bump(profile, "ddz_spring")
	if won and event.get("anti_spring", false) and event.role == "farmer": bump(profile, "ddz_anti")
	if won and int(event.get("bomb_count", 0)) >= 2: bump(profile, "ddz_bombs")
	if not won and (event.get("spring", false) or event.get("anti_spring", false)): bump(profile, "ddz_swept")
	var timestamp := Time.get_unix_time_from_system()
	var challenge_event := event.duplicate()
	challenge_event.result = "赢" if won else "输"
	ChallengeCatalog.record(profile, "doudizhu", challenge_event)
	var entry := event.duplicate(true)
	entry.merge({"game": "doudizhu", "result": "赢" if won else "输", "at": timestamp, "number": int(stats.count)}, true)
	profile.recent.push_front(entry)
	if profile.recent.size() > 20: profile.recent.resize(20)

static func bump(profile: Dictionary, key: String) -> void:
	var feats: Dictionary = profile.get("feats", {})
	feats[key] = int(feats.get(key, 0)) + 1
	profile["feats"] = feats

static func metric(profile: Dictionary, key: String) -> int:
	var games: Dictionary = profile.games
	var feats: Dictionary = profile.get("feats", {})
	if key.begins_with("collection."):
		return ChallengeCatalog.collection_progress(key.trim_prefix("collection."), feats)
	if key.begins_with("reel."):
		match key:
			"reel.comebacks":
				return count_scenes(feats, ["blackjack_12", "dice_12", "slots_9", "doudizhu_12"])
			"reel.close_calls":
				return count_scenes(feats, ["blackjack_3", "dice_0", "dice_1"])
			"reel.outtakes":
				return count_scenes(feats, ["blackjack_4", "dice_5", "slots_3", "doudizhu_7"])
	if key == "feat.dice_both":
		return mini(int(feats.get("dice_small", 0)), int(feats.get("dice_big", 0)))
	if key.begins_with("feat."):
		return int(feats.get(key.trim_prefix("feat."), 0))
	if key == "roles":
		return mini(int(games.doudizhu.landlord_wins), int(games.doudizhu.farmer_wins))
	if key in ["variety", "balanced", "all_balanced"]:
		var counts: Array = games.values().map(func(stats): return int(stats.count))
		counts.sort()
		if key == "variety": return counts.filter(func(count): return count > 0).size()
		return counts[1 if key == "balanced" else 0]
	if key.contains("."):
		var parts := key.split(".")
		return int(games[parts[0]][parts[1]])
	var value := 0
	for stats in games.values():
		match key:
			"participations": value += int(stats.count)
			"games_played": pass # Keep the original three-game achievement's meaning.
			"best_streak": value = maxi(value, int(stats.best_win_streak))
	if key == "games_played":
		for id in ["blackjack", "dice", "slots"]:
			value += 1 if int(games[id].count) > 0 else 0
	return value

static func count_scenes(feats: Dictionary, scenes: Array) -> int:
	var count := 0
	for scene in scenes:
		if int(feats.get("feat_" + scene, 0)) > 0:
			count += 1
	return count

static func unlock(profile: Dictionary, timestamp: float) -> void:
	for item in ACHIEVEMENTS:
		if not profile.achievements.has(item[0]) and metric(profile, item[5]) >= item[6]:
			profile.achievements[item[0]] = {"completed_at": timestamp, "claimed": false}

static func pay_achievements(wallet: Dictionary, timestamp: float) -> Array:
	var profile: Dictionary = wallet.player_profile
	var previous: Dictionary = profile.achievements.duplicate()
	unlock(profile, timestamp)
	var earned := []
	for item in ALL_ACHIEVEMENTS:
		var status: Dictionary = profile.achievements.get(item[0], {})
		if status.is_empty() or status.claimed: continue
		var currency: String = item[10] if item.size() > 10 else "chips"
		var field := "cash_balance" if currency == "cash" else "balance"
		var amount := int(item[3])
		if amount > MAX_EXACT_INTEGER - int(wallet[field]): continue
		wallet[field] = int(wallet[field]) + amount
		if currency == "chips": profile.reward_total += amount
		status.claimed = true
		if item.size() > 10 or previous.has(item[0]):
			earned.append({"name":item[1], "currency":currency, "amount":amount})
	return earned

static func record(profile: Dictionary, game: String, event: Dictionary) -> void:
	assert(game in GAME_NAMES and int(event.stake) > 0 and int(event.returned) >= 0)
	var stats: Dictionary = profile.games[game]
	stats.count += 1
	stats.wagered = mini(MAX_EXACT_INTEGER, int(stats.wagered) + int(event.stake))
	stats.returned = mini(MAX_EXACT_INTEGER, int(stats.returned) + int(event.returned))
	ChallengeCatalog.record(profile, game, event)
	var result: String = event.result
	var won := result in ["赢", "Blackjack"]
	var draw := result == "和"
	stats.wins += 1 if won else 0
	stats.draws += 1 if draw else 0
	stats.losses += 1 if not won and not draw else 0
	stats.win_streak = int(stats.win_streak) + 1 if won else 0
	stats.best_win_streak = maxi(int(stats.best_win_streak), int(stats.win_streak))
	# Slots streaks are consecutive paying spins, including returned stake.
	var streak_win := int(event.returned) > 0 if game == "slots" else won
	stats.streak = int(stats.streak) + 1 if streak_win else 0
	stats.best_streak = maxi(int(stats.best_streak), int(stats.streak))
	if game == "blackjack":
		stats.naturals += 1 if event.get("natural", false) else 0
		stats.busts += 1 if event.get("bust", false) else 0
		if won and int(event.get("doubles", 0)) > 0: bump(profile, "bj_double_win")
		if won and int(event.get("doubles", 0)) == 2: bump(profile, "bj_super_win")
		if draw and event.get("natural", false): bump(profile, "bj_natural_push")
	elif game == "slots":
		stats.payouts += 1 if int(event.returned) > 0 else 0
		if int(event.returned) == int(event.stake): bump(profile, "slot_push")
		var symbols: Array = event.get("symbols", [])
		if symbols.size() == 3 and symbols[0] == symbols[1] and symbols[0] == symbols[2]:
			bump(profile, "slot_triple")
			var special: String = {5:"slot_seven", 6:"slot_gem", 7:"slot_crown"}.get(int(symbols[0]), "")
			if not special.is_empty(): bump(profile, special)
		if int(event.returned) > int(stats.max_payout):
			stats.max_payout = int(event.returned)
			stats.max_multiple = float(event.returned) / float(event.stake)
	elif game == "dice":
		# Keep the reserved storage key for compatibility; live four-dice ties are 14.
		stats.sevens += 1 if event.get("correct_tie", false) else 0
	var timestamp := Time.get_unix_time_from_system()
	profile.recent.push_front({"game": game, "result": result, "stake": int(event.stake), "returned": int(event.returned), "net": int(event.returned) - int(event.stake), "at": timestamp, "number": int(stats.count)})
	if profile.recent.size() > 20:
		profile.recent.resize(20)

static func reward(profile: Dictionary, id: String) -> int:
	if not profile.achievements.has(id) or profile.achievements[id].claimed:
		return 0
	for item in LEGACY_ACHIEVEMENTS:
		if item[0] == id:
			return int(item[3])
	return 0

static func title_unlocked(profile: Dictionary, title: String) -> bool:
	if title.is_empty():
		return true
	for item in ALL_ACHIEVEMENTS:
		if item[4] == title and profile.achievements.has(item[0]):
			return true
	return false

static func valid(value: Variant) -> bool:
	if not value is Dictionary or not value.has_all(["schema", "avatar", "title", "games", "achievements", "recent", "reward_total"]):
		return false
	if value.schema != 1 or not is_number(value.avatar) or float(value.avatar) != float(int(value.avatar)) or int(value.avatar) < 1 or int(value.avatar) > 20 or not value.title is String:
		return false
	if value.has("welcome_complete") and not value.welcome_complete is bool: return false
	# New names use valid_nickname(); legacy names may predate its 12-character limit.
	if value.has("nickname") and not value.nickname is String: return false
	if not value.games is Dictionary or not value.achievements is Dictionary or not value.recent is Array or value.recent.size() > 20 or not is_number(value.reward_total):
		return false
	var feats: Variant = value.get("feats", {})
	if not feats is Dictionary:
		return false
	for key in feats:
		var count: Variant = feats[key]
		if not key is String or not is_number(count) or float(count) != float(int(count)):
			return false
	var defaults := fresh()
	for game in GAME_NAMES:
		if not value.games.get(game) is Dictionary:
			return false
		var stats: Dictionary = value.games[game]
		for field in defaults.games[game]:
			if game == "doudizhu" and field == "net":
				if not (stats.get(field) is int or stats.get(field) is float) or not is_finite(float(stats[field])) or float(stats[field]) != float(int(stats[field])):
					return false
				continue
			if not is_number(stats.get(field)):
				return false
		if stats.count != stats.wins + stats.draws + stats.losses or stats.best_streak < stats.streak or stats.best_streak > stats.count:
			return false
	var claimed := 0
	for id in value.achievements:
		var known := false
		for item in ALL_ACHIEVEMENTS:
			if item[0] == id:
				known = true
				var entry: Variant = value.achievements[id]
				if not entry is Dictionary or not is_number(entry.get("completed_at")) or not entry.get("claimed") is bool:
					return false
				if entry.claimed and (item.size() < 11 or item[10] == "chips"):
					claimed += int(item[3])
		if not known:
			return false
	if claimed != int(value.reward_total) or not title_unlocked(value, value.title):
		return false
	for entry in value.recent:
		if entry is Dictionary and entry.get("game") == "doudizhu":
			if not entry.has_all(["result", "net", "at", "number", "round_id", "role", "winner_side", "base_stake", "effective_multiplier", "bomb_count", "spring", "anti_spring"]):
				return false
			if entry.result not in ["赢", "输"] or entry.role not in ["landlord", "farmer"] or entry.winner_side not in ["landlord", "farmers"]:
				return false
			if not (entry.net is int or entry.net is float) or not is_finite(float(entry.net)) or float(entry.net) != float(int(entry.net)) or (entry.result == "赢") != (entry.net > 0):
				return false
			for field in ["at", "number", "base_stake", "effective_multiplier", "bomb_count"]:
				if not is_number(entry[field]): return false
			if not entry.round_id is String or not entry.spring is bool or not entry.anti_spring is bool: return false
			continue
		if not entry is Dictionary or not entry.has_all(["game", "result", "stake", "returned", "net", "at", "number"]) or not entry.game in GAME_NAMES or not entry.result is String:
			return false
		for field in ["stake", "returned", "at", "number"]:
			if not is_number(entry[field]):
				return false
		if not (entry.net is int or entry.net is float) or entry.net != entry.returned - entry.stake:
			return false
	return true

static func valid_nickname(value: String) -> bool:
	if value != value.strip_edges() or value.is_empty() or value.length() > 12:
		return false
	for index in value.length():
		var code := value.unicode_at(index)
		if code < 32 or code in [127, 0x2028, 0x2029, 0xFEFF] or (code >= 0x200B and code <= 0x200F) or (code >= 0x202A and code <= 0x202E) or (code >= 0x2066 and code <= 0x2069):
			return false
	return true

static func is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0

static func avatar_path(id: int) -> String:
	return "res://assets/player_avatars/avatar_%02d.png" % (id if id in AVATAR_IDS else 1)
