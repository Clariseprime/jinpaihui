extends RefCounted
## 斗地主对局会话（SPEC_v1 §3.2/§3.3/§5/§9、INTERNAL_API §3/§6/§7/§10）。
##
## create / dispatch / observe / export_snapshot / restore / settlement
##
## 铁律：
##  * create 失败不留半初始化状态，已初始化对象不被 create 清空。
##  * dispatch 失败不改 revision、events 为空、不写去重表。
##  * observe 只含公开信息：不含牌堆顺序、对手手牌、seed、随机流 state、快照。
##  * seed 与随机流 state 一律十进制字符串；同一 seed + 同一命令序列 → 同一结果。
##  * 规则层调用一律带快照里的 config.rules（Q6），不改写任何静态状态。

const Cards = preload("res://scripts/doudizhu/cards.gd")
const Rules = preload("res://scripts/doudizhu/rules.gd")
const Cut = preload("res://scripts/doudizhu/cut.gd")
const Counter = preload("res://scripts/doudizhu/counter.gd")
const Settlement = preload("res://scripts/doudizhu/settlement.gd")

const SCHEMA_VERSION := 1
const SEAT_COUNT := 3
const HAND_SIZE := 17
const BOTTOM_SIZE := 3
const DECK_SIZE := 54
const CARD_ID_MAX := 53
const MAX_INT64 := 9223372036854775807

const PHASE_BIDDING := "bidding"
const PHASE_REDEAL := "redeal_pending"
const PHASE_PLAYING := "playing"
const PHASE_FINISHED := "finished"

const SIDE_LANDLORD := "landlord"
const SIDE_FARMERS := "farmers"

## 规则开关默认值由规则层单一维护（INTERNAL_API §2 / §8），这里不再复制一份。
const DEFAULT_MULTIPLIER_CAP := 1024

## 四档难度只影响发牌策略（以及 AI 侧），不进入 rules.gd / cards.gd。
const DIFFICULTY_NOVICE := "新手"
const DIFFICULTY_INTERMEDIATE := "中级"
const DIFFICULTY_VETERAN := "老手"
const DIFFICULTY_RICH := "顶富"
const DEFAULT_DIFFICULTY := "中级"
## 仅不洗牌玩法和旧快照使用候选数，经典场各档均只洗一次。
const DIFFICULTY_CANDIDATES := {
	"新手": 1,
	"中级": 2,
	"老手": 6,
	"顶富": 14,
}
## 宿主侧英文别名（与 AI 侧同一张表，hard 指最难档 = 顶富）。
const DIFFICULTY_ALIASES := {
	"easy": "新手",
	"normal": "中级",
	"hard": "顶富",
}

const ERROR_INVALID_PHASE := "INVALID_PHASE"
const ERROR_NOT_YOUR_TURN := "NOT_YOUR_TURN"
const ERROR_STALE_REVISION := "STALE_REVISION"
const ERROR_INVALID_CARD := "INVALID_CARD"
const ERROR_CARD_NOT_OWNED := "CARD_NOT_OWNED"
const ERROR_INVALID_PATTERN := "INVALID_PATTERN"
const ERROR_CANNOT_BEAT := "CANNOT_BEAT"
const ERROR_PASS_NOT_ALLOWED := "PASS_NOT_ALLOWED"
const ERROR_INVALID_BID := "INVALID_BID"
const ERROR_UNKNOWN_COMMAND := "UNKNOWN_COMMAND"
const ERROR_COMMAND_CONFLICT := "COMMAND_CONFLICT"
const ERROR_INVALID_SNAPSHOT := "INVALID_SNAPSHOT"
const ERROR_NOT_INITIALIZED := "NOT_INITIALIZED"
const ERROR_INVALID_CONFIG := "INVALID_CONFIG"
const ERROR_NOT_FINISHED := "NOT_FINISHED"
const ERROR_INVALID_SEAT := "INVALID_SEAT"

var _initialized := false
var _state: Dictionary = {}
var _rng_shuffle := RandomNumberGenerator.new()
var _rng_bid := RandomNumberGenerator.new()


# ============================================================ create

func create(config: Dictionary) -> Dictionary:
	if _initialized:
		return _fail(ERROR_INVALID_PHASE, "本实例已初始化；重新开局请新建 session 实例")
	if typeof(config) != TYPE_DICTIONARY:
		return _fail(ERROR_INVALID_CONFIG, "config 必须是 Dictionary")

	var round_id_value: Variant = config.get("round_id")
	if typeof(round_id_value) != TYPE_STRING or String(round_id_value) == "":
		return _fail(ERROR_INVALID_CONFIG, "round_id 必须是非空字符串")
	var round_id := String(round_id_value)

	var ruleset_value: Variant = config.get("ruleset_id")
	if typeof(ruleset_value) != TYPE_STRING or String(ruleset_value) == "":
		return _fail(ERROR_INVALID_CONFIG, "ruleset_id 必须是非空字符串")
	var ruleset_id := String(ruleset_value)

	var seed_value: Variant = config.get("seed")
	if typeof(seed_value) != TYPE_STRING or not _is_decimal_string(String(seed_value)):
		return _fail(ERROR_INVALID_CONFIG, "seed 必须是十进制整数字符串")
	var seed_text := String(seed_value)

	var base_stake_value: Variant = config.get("base_stake")
	if typeof(base_stake_value) != TYPE_INT:
		return _fail(ERROR_INVALID_CONFIG, "base_stake 必须是整数")
	var base_stake := int(base_stake_value)

	var rules_in := {}
	if config.has("rules"):
		if typeof(config["rules"]) != TYPE_DICTIONARY:
			return _fail(ERROR_INVALID_CONFIG, "rules 必须是 Dictionary")
		rules_in = (config["rules"] as Dictionary).duplicate(true)

	var cap_value: Variant = DEFAULT_MULTIPLIER_CAP
	if rules_in.has("multiplier_cap"):
		cap_value = rules_in["multiplier_cap"]
	elif config.has("multiplier_cap"):
		cap_value = config["multiplier_cap"]
	if typeof(cap_value) != TYPE_INT:
		return _fail(ERROR_INVALID_CONFIG, "multiplier_cap 必须是整数")
	var multiplier_cap := int(cap_value)

	var stake_check := Settlement.validate_config(base_stake, multiplier_cap)
	if not bool(stake_check.get("ok", false)):
		return _fail(ERROR_INVALID_CONFIG, String((stake_check.get("error", {}) as Dictionary).get("message", "结算参数非法")))

	var starting_bidder := -1
	if config.has("starting_bidder"):
		var bidder_value: Variant = config["starting_bidder"]
		if typeof(bidder_value) != TYPE_INT:
			return _fail(ERROR_INVALID_CONFIG, "starting_bidder 必须是整数")
		starting_bidder = int(bidder_value)
		if starting_bidder < -1 or starting_bidder >= SEAT_COUNT:
			return _fail(ERROR_INVALID_CONFIG, "starting_bidder 只能是 -1 或 0..2")

	var rules_check := _resolve_rules(rules_in, multiplier_cap)
	if not bool(rules_check.get("ok", false)):
		return _fail(ERROR_INVALID_CONFIG, String(rules_check.get("message", "规则开关非法")))
	var rules: Dictionary = rules_check["rules"]
	if ruleset_id == Cut.IDS[2]: rules.double_deck = true

	var difficulty_check := _resolve_difficulty(config)
	if not bool(difficulty_check.get("ok", false)):
		return _fail(ERROR_INVALID_CONFIG, String(difficulty_check.get("message", "difficulty 非法")))
	var difficulty := String(difficulty_check["difficulty"])
	var warnings: Array = []
	if difficulty_check.has("warning"):
		var difficulty_warning := String(difficulty_check["warning"])
		warnings.append(difficulty_warning)
		push_warning(difficulty_warning)

	# ---- 全部校验通过后才构造状态，失败路径不触碰任何成员 ----
	var rng_shuffle := RandomNumberGenerator.new()
	var rng_bid := RandomNumberGenerator.new()
	# 洗牌流 = seed 文本 + round_id 派生（RULES §2.1，2026-11-15 裁定）：宿主整局会话复用同一 seed
	# 也不会每局发同一副牌。首叫流单独派生（§2.4），两条流互不消耗。
	rng_shuffle.seed = _derive_shuffle_seed(seed_text, round_id)
	rng_bid.seed = _derive_bidder_seed(seed_text, round_id)

	var joker_magnet: bool = config.get("joker_magnet", false) == true
	var dealt := _deal_with_policy(rng_shuffle, difficulty, joker_magnet, ruleset_id, config.get("previous_pack", []))
	var hands: Array = dealt["hands"]
	var bottom: Array = dealt["bottom"]
	var deal_policy: Dictionary = dealt["policy"]

	var start_bidder := starting_bidder
	if start_bidder < 0:
		start_bidder = rng_bid.randi_range(0, SEAT_COUNT - 1)

	var state := {
		"schema_version": SCHEMA_VERSION,
		"round_id": round_id,
		"ruleset_id": ruleset_id,
		"revision": 1,
		"phase": PHASE_BIDDING,
		"seed": seed_text,
		"rng_shuffle_state": str(int(rng_shuffle.state)),
		"rng_bid_state": str(int(rng_bid.state)),
		"difficulty": difficulty,
		"joker_magnet": joker_magnet,
		"deal_policy": deal_policy,
		"starting_bidder": start_bidder,
		"starting_bidder_fixed": starting_bidder,
		"bid_count": 0,
		"bids": [-1, -1, -1],
		"bid_current": 0,
		"hands": hands,
		"bottom": bottom,
		"landlord": -1,
		"current_seat": start_bidder,
		"target": {},
		"target_seat": -1,
		"pass_streak": 0,
		"plays_count": [0, 0, 0],
		"history": [],
		"bomb_count": 0,
		"rocket_count": 0,
		"spring": false,
		"anti_spring": false,
		"cap_notified": false,
		"multiplier": Settlement.multiplier(1, 0, 0, false, false, multiplier_cap),
		"base_stake": base_stake,
		"multiplier_cap": multiplier_cap,
		"rules": rules,
		"finished": false,
		"winner_side": "",
		"settlement": {},
		"last_seq": 0,
		"dedup": {},
	}

	var events: Array = []
	_emit(state, events, "round_created", {
		"round_id": round_id,
		"ruleset_id": ruleset_id,
		"starting_bidder": start_bidder,
		"seed_id": _seed_id(seed_text),
	})
	_emit(state, events, "deal_completed", {
		"hand_sizes": [hands[0].size(), hands[1].size(), hands[2].size()],
		"bottom_count": bottom.size(),
	})

	_rng_shuffle = rng_shuffle
	_rng_bid = rng_bid
	_state = state
	_initialized = true
	var created_result := {"ok": true, "error": null, "revision": 1, "events": events}
	if not warnings.is_empty():
		created_result["warnings"] = warnings
	return created_result


# ============================================================ dispatch

func dispatch(command: Dictionary) -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"error": {"code": ERROR_NOT_INITIALIZED, "message": "尚未 create() 或 restore()"},
			"revision": 0,
			"events": [],
		}
	var command_id_value: Variant = command.get("command_id")
	if typeof(command_id_value) != TYPE_STRING or String(command_id_value) == "":
		return _fail(ERROR_UNKNOWN_COMMAND, "command_id 必须是非空字符串")
	var command_id := String(command_id_value)
	var fingerprint := _fingerprint(command)

	if _state.dedup.has(command_id):
		var record: Dictionary = _state.dedup[command_id]
		if String(record.get("fingerprint", "")) == fingerprint:
			return ((record.get("result", {}) as Dictionary).duplicate(true))
		return _fail(ERROR_COMMAND_CONFLICT, "command_id %s 已被不同内容的命令占用" % command_id)

	var expected_value: Variant = command.get("expected_revision")
	if typeof(expected_value) != TYPE_INT:
		return _fail(ERROR_UNKNOWN_COMMAND, "expected_revision 必须是整数")
	if int(expected_value) != int(_state.revision):
		return _fail(
			ERROR_STALE_REVISION,
			"expected_revision 过期：命令 %d，当前 %d" % [int(expected_value), int(_state.revision)]
		)

	var type_value: Variant = command.get("type")
	if typeof(type_value) != TYPE_STRING:
		return _fail(ERROR_UNKNOWN_COMMAND, "type 必须是非空字符串")
	var command_type := String(type_value)
	if command_type != "bid" and command_type != "play" and command_type != "pass" and command_type != "redeal":
		return _fail(ERROR_UNKNOWN_COMMAND, "未知命令类型：%s" % command_type)

	var outcome := _execute(command_type, command)
	if not bool(outcome.get("ok", false)):
		return _fail(String(outcome.get("code", ERROR_UNKNOWN_COMMAND)), String(outcome.get("message", "")))

	var events: Array = outcome["events"]
	var result := {"ok": true, "error": null, "revision": int(outcome["revision"]), "events": events}
	_state.dedup[command_id] = {"fingerprint": fingerprint, "result": result.duplicate(true)}
	return result


func _execute(command_type: String, command: Dictionary) -> Dictionary:
	match command_type:
		"bid":
			if String(_state.phase) != PHASE_BIDDING:
				return _bad(ERROR_INVALID_PHASE, "叫分只允许在 bidding 阶段（当前 %s）" % String(_state.phase))
			var bid_seat_check := _actor_seat(command)
			if not bool(bid_seat_check.get("ok", false)):
				return bid_seat_check
			var bid_seat := int(bid_seat_check["seat"])
			var score_check := _check_bid_score(command, bid_seat)
			if not bool(score_check.get("ok", false)):
				return score_check
			return _apply_bid(bid_seat, int(score_check["score"]))
		"play":
			if String(_state.phase) != PHASE_PLAYING:
				return _bad(ERROR_INVALID_PHASE, "出牌只允许在 playing 阶段（当前 %s）" % String(_state.phase))
			var play_seat_check := _actor_seat(command)
			if not bool(play_seat_check.get("ok", false)):
				return play_seat_check
			var play_seat := int(play_seat_check["seat"])
			var move_check := _check_play(command, play_seat)
			if not bool(move_check.get("ok", false)):
				return move_check
			return _apply_play(play_seat, move_check["move"])
		"pass":
			if String(_state.phase) != PHASE_PLAYING:
				return _bad(ERROR_INVALID_PHASE, "不出只允许在 playing 阶段（当前 %s）" % String(_state.phase))
			var pass_seat_check := _actor_seat(command)
			if not bool(pass_seat_check.get("ok", false)):
				return pass_seat_check
			if (_state.target as Dictionary).is_empty():
				return _bad(ERROR_PASS_NOT_ALLOWED, "领出不能不出")
			return _apply_pass(int(pass_seat_check["seat"]))
		"redeal":
			if String(_state.phase) != PHASE_REDEAL:
				return _bad(ERROR_INVALID_PHASE, "redeal 只允许在 redeal_pending 阶段（当前 %s）" % String(_state.phase))
			var redeal_seat_value: Variant = command.get("seat")
			if typeof(redeal_seat_value) != TYPE_INT:
				return _bad(ERROR_INVALID_SEAT, "redeal 的 seat 必须是整数 -1")
			if int(redeal_seat_value) != -1:
				return _bad(ERROR_INVALID_SEAT, "redeal 只允许宿主 seat=-1")
			return _apply_redeal()
	return _bad(ERROR_UNKNOWN_COMMAND, "未知命令类型：%s" % command_type)


func _actor_seat(command: Dictionary) -> Dictionary:
	var seat_value: Variant = command.get("seat")
	if typeof(seat_value) != TYPE_INT:
		return _bad(ERROR_INVALID_SEAT, "seat 必须是整数")
	var seat := int(seat_value)
	if seat < 0 or seat >= SEAT_COUNT:
		return _bad(ERROR_INVALID_SEAT, "seat 越界：%d" % seat)
	if seat != int(_state.current_seat):
		return _bad(ERROR_NOT_YOUR_TURN, "现在轮到座位 %d，不是 %d" % [int(_state.current_seat), seat])
	return {"ok": true, "seat": seat}


func _check_bid_score(command: Dictionary, seat: int) -> Dictionary:
	var score_value: Variant = command.get("score")
	if typeof(score_value) != TYPE_INT:
		return _bad(ERROR_INVALID_BID, "score 必须是整数")
	var score := int(score_value)
	if score < 0 or score > 3:
		return _bad(ERROR_INVALID_BID, "叫分只能是 0/1/2/3，收到 %d" % score)
	var bids: Array = _state.bids
	if int(bids[seat]) != -1:
		return _bad(ERROR_INVALID_BID, "座位 %d 已经表过态" % seat)
	if score != 0 and score <= int(_state.bid_current):
		return _bad(ERROR_INVALID_BID, "必须严格高于当前最高分 %d，收到 %d" % [int(_state.bid_current), score])
	return {"ok": true, "score": score}


func _check_play(command: Dictionary, seat: int) -> Dictionary:
	if not command.has("cards"):
		return _bad(ERROR_UNKNOWN_COMMAND, "play 缺少 cards")
	var cards_value: Variant = command.get("cards")
	if typeof(cards_value) != TYPE_ARRAY:
		return _bad(ERROR_INVALID_CARD, "cards 必须是数组")
	var raw_cards: Array = cards_value
	if raw_cards.is_empty():
		return _bad(ERROR_INVALID_CARD, "cards 不能为空")
	var card_ids: Array = []
	var seen := {}
	for raw_card in raw_cards:
		if typeof(raw_card) != TYPE_INT:
			return _bad(ERROR_INVALID_CARD, "cards 只能是整数牌 ID")
		var card_id := int(raw_card)
		if card_id < 0 or card_id > (107 if _state.ruleset_id == Cut.IDS[2] else CARD_ID_MAX):
			return _bad(ERROR_INVALID_CARD, "牌 ID 越界：%d" % card_id)
		if seen.has(card_id):
			return _bad(ERROR_INVALID_CARD, "牌 ID 重复：%d" % card_id)
		seen[card_id] = true
		card_ids.append(card_id)
	card_ids.sort()

	var hand: Array = _state.hands[seat]
	for card_id in card_ids:
		if not (hand as Array).has(int(card_id)):
			return _bad(ERROR_CARD_NOT_OWNED, "座位 %d 手里没有牌 %d" % [seat, int(card_id)])

	if not command.has("pattern") or typeof(command["pattern"]) != TYPE_STRING:
		return _bad(ERROR_UNKNOWN_COMMAND, "play 缺少 pattern")
	var pattern := String(command["pattern"])
	if not Rules.PATTERNS.has(pattern):
		return _bad(ERROR_INVALID_PATTERN, "未知牌型：%s" % pattern)
	if not command.has("main_rank") or typeof(command["main_rank"]) != TYPE_INT:
		return _bad(ERROR_UNKNOWN_COMMAND, "play 缺少 main_rank")
	var main_rank := int(command["main_rank"])

	var move: Dictionary = Rules.normalize(card_ids, pattern, main_rank, _state.rules)
	if (move as Dictionary).is_empty():
		return _bad(ERROR_INVALID_PATTERN, "牌组不构成声明的牌型 %s / main_rank %d" % [pattern, main_rank])

	var target: Dictionary = _state.target
	if not target.is_empty():
		if not Rules.beats(move, target, _state.rules):
			return _bad(ERROR_CANNOT_BEAT, "牌型 %s 压不过当前要压的牌" % pattern)
	return {"ok": true, "move": move}


# ------------------------------------------------------------ 状态迁移

func _apply_bid(seat: int, score: int) -> Dictionary:
	_state.revision = int(_state.revision) + 1
	var events: Array = []
	var bids: Array = _state.bids
	bids[seat] = score
	_state.bid_count = int(_state.bid_count) + 1
	if score > int(_state.bid_current):
		_state.bid_current = score
	_state.multiplier = _compute_multiplier()
	_emit(_state, events, "bid_placed", {
		"seat": seat,
		"score": score,
		"bid_current": int(_state.bid_current),
	})

	var bidding_closed := score == 3 or int(_state.bid_count) >= SEAT_COUNT
	if not bidding_closed:
		_state.current_seat = (int(_state.starting_bidder) + int(_state.bid_count)) % SEAT_COUNT
		return {"ok": true, "revision": int(_state.revision), "events": events}

	if int(_state.bid_current) <= 0:
		_state.phase = PHASE_REDEAL
		_state.current_seat = -1
		_emit(_state, events, "redeal_required", {})
		return {"ok": true, "revision": int(_state.revision), "events": events}

	var landlord := _best_bid_seat(bids, int(_state.bid_current))
	_state.landlord = landlord
	var merged: Array = (_state.hands[landlord] as Array).duplicate()
	merged.append_array(_state.bottom as Array)
	merged.sort()
	_state.hands[landlord] = merged
	_state.phase = PHASE_PLAYING
	_state.current_seat = landlord
	_state.target = {}
	_state.target_seat = -1
	_state.pass_streak = 0
	_state.multiplier = _compute_multiplier()
	_emit(_state, events, "landlord_selected", {
		"landlord": landlord,
		"bottom_cards": (_state.bottom as Array).duplicate(),
		"hand_sizes": _hand_sizes(),
	})
	_emit(_state, events, "turn_changed", {"seat": landlord})
	return {"ok": true, "revision": int(_state.revision), "events": events}


func _apply_play(seat: int, move: Dictionary) -> Dictionary:
	_state.revision = int(_state.revision) + 1
	var events: Array = []
	var hand: Array = _state.hands[seat]
	var played_cards: Array = (move["cards"] as Array).duplicate()
	for card_id in played_cards:
		hand.erase(int(card_id))
	var plays: Array = _state.plays_count
	plays[seat] = int(plays[seat]) + 1
	_state.target = move.duplicate(true)
	_state.target_seat = seat
	_state.pass_streak = 0

	var pattern := String(move.get("pattern", ""))
	if pattern == "bomb":
		_state.bomb_count = int(_state.bomb_count) + 1
	elif pattern == "rocket":
		_state.rocket_count = int(_state.rocket_count) + 1

	var finished := hand.is_empty()
	if finished:
		_state.winner_side = SIDE_LANDLORD if seat == int(_state.landlord) else SIDE_FARMERS
		_state.spring = _is_spring(seat)
		_state.anti_spring = _is_anti_spring(seat)

	var previous_multiplier := int(_state.multiplier)
	var previous_cap_notified := bool(_state.cap_notified)
	var new_multiplier := _compute_multiplier()

	var played_event := _emit(_state, events, "cards_played", {
		"seat": seat,
		"move": move.duplicate(true),
	})
	var history: Array = _state.history
	history.append({
		"revision": int(_state.revision),
		"seq": int(played_event["seq"]),
		"seat": seat,
		"move": move.duplicate(true),
	})

	_state.multiplier = new_multiplier
	if new_multiplier != previous_multiplier or (new_multiplier == int(_state.multiplier_cap) and not previous_cap_notified):
		_emit(_state, events, "multiplier_changed", {
			"multiplier": new_multiplier,
			"breakdown": _breakdown(),
		})
		if new_multiplier >= int(_state.multiplier_cap):
			_state.cap_notified = true

	if finished:
		_state.phase = PHASE_FINISHED
		_state.finished = true
		_state.current_seat = -1
		_state.settlement = _build_settlement()
		_emit(_state, events, "round_finished", {
			"winner_side": String(_state.winner_side),
			"landlord": int(_state.landlord),
		})
		return {"ok": true, "revision": int(_state.revision), "events": events}

	_state.current_seat = (seat + SEAT_COUNT - 1) % SEAT_COUNT
	_emit(_state, events, "turn_changed", {"seat": int(_state.current_seat)})
	return {"ok": true, "revision": int(_state.revision), "events": events}


func _apply_pass(seat: int) -> Dictionary:
	_state.revision = int(_state.revision) + 1
	var events: Array = []
	_state.pass_streak = int(_state.pass_streak) + 1
	var passed_event := _emit(_state, events, "player_passed", {"seat": seat})
	var history: Array = _state.history
	history.append({
		"revision": int(_state.revision),
		"seq": int(passed_event["seq"]),
		"seat": seat,
		"move": {"type": "pass", "cards": []},
	})

	if int(_state.pass_streak) >= 2:
		var leader := int(_state.target_seat)
		_state.target = {}
		_state.target_seat = -1
		_state.pass_streak = 0
		_state.current_seat = leader
		_emit(_state, events, "trick_closed", {"leader": leader})
		return {"ok": true, "revision": int(_state.revision), "events": events}

	_state.current_seat = (seat + SEAT_COUNT - 1) % SEAT_COUNT
	_emit(_state, events, "turn_changed", {"seat": int(_state.current_seat)})
	return {"ok": true, "revision": int(_state.revision), "events": events}


func _apply_redeal() -> Dictionary:
	_state.revision = int(_state.revision) + 1
	var events: Array = []
	# 重发沿用同一难度与同一条洗牌流（继续往下抽），选牌逻辑与 create 完全一致。
	var dealt := _deal_with_policy(_rng_shuffle, String(_state.difficulty), _state.get("joker_magnet", false), _state.ruleset_id)
	_state.hands = dealt["hands"]
	_state.bottom = dealt["bottom"]
	_state.deal_policy = dealt["policy"]
	_state.rng_shuffle_state = str(int(_rng_shuffle.state))

	if int(_state.starting_bidder_fixed) >= 0:
		_state.starting_bidder = int(_state.starting_bidder_fixed)
	else:
		_state.starting_bidder = _rng_bid.randi_range(0, SEAT_COUNT - 1)
	_state.rng_bid_state = str(int(_rng_bid.state))

	_state.phase = PHASE_BIDDING
	_state.bids = [-1, -1, -1]
	_state.bid_current = 0
	_state.bid_count = 0
	_state.landlord = -1
	_state.current_seat = int(_state.starting_bidder)
	_state.target = {}
	_state.target_seat = -1
	_state.pass_streak = 0
	_state.plays_count = [0, 0, 0]
	_state.history = []
	_state.bomb_count = 0
	_state.rocket_count = 0
	_state.spring = false
	_state.anti_spring = false
	_state.cap_notified = false
	_state.winner_side = ""
	_state.finished = false
	_state.settlement = {}
	_state.multiplier = _compute_multiplier()

	_emit(_state, events, "deal_completed", {
		"hand_sizes": _hand_sizes(),
		"bottom_count": _state.bottom.size(),
	})
	_emit(_state, events, "turn_changed", {"seat": int(_state.starting_bidder)})
	return {"ok": true, "revision": int(_state.revision), "events": events}


# ============================================================ observe

func observe(viewer_seat: int) -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"error": {"code": ERROR_NOT_INITIALIZED, "message": "尚未 create() 或 restore()"},
		}
	if viewer_seat < -1 or viewer_seat >= SEAT_COUNT:
		return {
			"ok": false,
			"error": {"code": ERROR_INVALID_SEAT, "message": "viewer_seat 只能是 -1..2"},
		}

	var hand: Array = []
	if viewer_seat >= 0:
		hand = (_state.hands[viewer_seat] as Array).duplicate()

	var observation := {
		"schema_version": SCHEMA_VERSION,
		"round_id": String(_state.round_id),
		"ruleset_id": String(_state.ruleset_id),
		"revision": int(_state.revision),
		"phase": String(_state.phase),
		"viewer_seat": viewer_seat,
		"hand": hand,
		"hand_sizes": _hand_sizes(),
		"landlord": int(_state.landlord),
		"bottom_cards": _public_bottom(),
		"bids": (_state.bids as Array).duplicate(),
		"bid_current": int(_state.bid_current),
		"current_seat": int(_state.current_seat),
		"target": (_state.target as Dictionary).duplicate(true),
		"target_seat": int(_state.target_seat),
		"pass_streak": int(_state.pass_streak),
		"plays_count": (_state.plays_count as Array).duplicate(),
		"history": (_state.history as Array).duplicate(true),
		"multiplier": int(_state.multiplier),
		"multiplier_breakdown": _breakdown(),
		"counter": {},
		"legal_actions": [],
		"finished": bool(_state.finished),
		"winner_side": String(_state.winner_side),
	}

	var legal: Array = []
	if viewer_seat >= 0 and String(_state.phase) == PHASE_PLAYING and viewer_seat == int(_state.current_seat):
		legal = Rules.legal_moves(
			(_state.hands[viewer_seat] as Array).duplicate(),
			(_state.target as Dictionary).duplicate(true),
			_state.rules.merged({"packet_moves":true}) if _state.ruleset_id==Cut.IDS[1] else _state.rules
		)
	observation["legal_actions"] = legal
	observation["counter"] = Counter.build(observation)
	return observation


# ============================================================ snapshot

func export_snapshot() -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"error": {"code": ERROR_NOT_INITIALIZED, "message": "尚未 create() 或 restore()"},
		}
	_state.rng_shuffle_state = str(int(_rng_shuffle.state))
	_state.rng_bid_state = str(int(_rng_bid.state))
	return {"ok": true, "error": null, "snapshot": (_state as Dictionary).duplicate(true)}


func restore(snapshot: Dictionary) -> Dictionary:
	var checked := _check_snapshot(_bridge_json_numbers(snapshot))
	if not bool(checked.get("ok", false)):
		return _fail(ERROR_INVALID_SNAPSHOT, String(checked.get("message", "快照校验失败")))

	var new_state: Dictionary = checked["state"]
	_state = new_state
	_rng_shuffle.seed = 0
	_rng_shuffle.state = int(checked["rng_shuffle"])
	_rng_bid.seed = 0
	_rng_bid.state = int(checked["rng_bid"])
	_initialized = true
	return {"ok": true, "error": null, "revision": int(_state.revision), "events": []}


## JSON 桥接（CONTRACT §11「JSON 往返后必须能恢复」）。
##
## Godot 4 的 JSON.parse_string 把**所有**数字读成 float，因此 JSON.stringify 往返后
## 整数会变成 3.0 这样的 float。这里只做「精确整值 float → int」的还原：
##   * 整值且在 2^53 安全范围内 → 还原成 int（无损，不算截断）；
##   * 1.5、NaN、inf、超出 2^53 → 原样保留，交给后面的严格校验拒绝；
##   * 字符串 "1" 永远不会被当成整数。
## 这样既满足 JSON 往返，又保持 CONTRACT §0 的「不静默转换」。
func _bridge_json_numbers(value: Variant) -> Variant:
	if typeof(value) == TYPE_FLOAT:
		var number := float(value)
		if not is_finite(number):
			return value
		if number != floor(number):
			return value
		if absf(number) > 9007199254740992.0:
			return value
		return int(number)
	if typeof(value) == TYPE_ARRAY:
		var array_out: Array = []
		for item in (value as Array):
			array_out.append(_bridge_json_numbers(item))
		return array_out
	if typeof(value) == TYPE_DICTIONARY:
		var dict_out := {}
		var source: Dictionary = value
		for key in source.keys():
			dict_out[key] = _bridge_json_numbers(source[key])
		return dict_out
	return value


# ============================================================ settlement

func settlement() -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"error": {"code": ERROR_NOT_INITIALIZED, "message": "尚未 create() 或 restore()"},
			"revision": 0,
			"events": [],
		}
	if String(_state.phase) != PHASE_FINISHED or not bool(_state.finished):
		return {
			"ok": false,
			"error": {"code": ERROR_NOT_FINISHED, "message": "本局尚未结束"},
			"revision": int(_state.revision),
			"events": [],
		}
	return {"ok": true, "error": null, "settlement": (_state.settlement as Dictionary).duplicate(true)}


# ============================================================ 内部：事件与派生值

func _emit(state: Dictionary, events: Array, event_type: String, payload: Dictionary) -> Dictionary:
	var seq := int(state.last_seq) + 1
	state.last_seq = seq
	var event := {
		"seq": seq,
		"round_id": String(state.round_id),
		"revision": int(state.revision),
		"type": event_type,
		"payload": payload.duplicate(true),
	}
	events.append(event)
	return event


func _hand_sizes() -> Array:
	var hands: Array = _state.hands
	return [(hands[0] as Array).size(), (hands[1] as Array).size(), (hands[2] as Array).size()]


func _public_bottom() -> Array:
	if int(_state.landlord) < 0:
		return []
	return (_state.bottom as Array).duplicate()


func _effective_bid() -> int:
	var bid := int(_state.bid_current)
	if bid < 1:
		bid = 1
	return bid


func _compute_multiplier() -> int:
	return Settlement.multiplier(
		_effective_bid(),
		int(_state.bomb_count),
		int(_state.rocket_count),
		bool(_state.spring),
		bool(_state.anti_spring),
		int(_state.multiplier_cap)
	)


func _breakdown() -> Dictionary:
	return Settlement.breakdown(
		_effective_bid(),
		int(_state.bomb_count),
		int(_state.rocket_count),
		bool(_state.spring),
		bool(_state.anti_spring),
		int(_state.multiplier_cap)
	)


func _build_settlement() -> Dictionary:
	return Settlement.compute(
		String(_state.round_id),
		String(_state.winner_side),
		int(_state.landlord),
		int(_state.base_stake),
		int(_state.bid_current),
		int(_state.multiplier),
		_breakdown()
	)


func _is_spring(winner_seat: int) -> bool:
	if not bool((_state.rules as Dictionary).get("spring_enabled", true)):
		return false
	if String(_state.winner_side) != SIDE_LANDLORD:
		return false
	var plays: Array = _state.plays_count
	for seat in range(SEAT_COUNT):
		if seat == winner_seat:
			continue
		if int(plays[seat]) != 0:
			return false
	return true


func _is_anti_spring(winner_seat: int) -> bool:
	if not bool((_state.rules as Dictionary).get("anti_spring_enabled", true)):
		return false
	if String(_state.winner_side) != SIDE_FARMERS:
		return false
	var plays: Array = _state.plays_count
	return int(plays[int(_state.landlord)]) == 1 and int(_state.landlord) >= 0


func _best_bid_seat(bids: Array, best_score: int) -> int:
	for seat in range(SEAT_COUNT):
		if int(bids[seat]) == best_score:
			return seat
	return -1


# ============================================================ 内部：发牌与随机

func _resolve_difficulty(config: Dictionary) -> Dictionary:
	var difficulty := DEFAULT_DIFFICULTY
	if not config.has("difficulty"):
		return {"ok": true, "difficulty": difficulty}
	var raw_value: Variant = config["difficulty"]
	if typeof(raw_value) != TYPE_STRING:
		return {"ok": false, "message": "difficulty 必须是字符串"}
	var raw := String(raw_value)
	if DIFFICULTY_ALIASES.has(raw):
		return {"ok": true, "difficulty": String(DIFFICULTY_ALIASES[raw])}
	if DIFFICULTY_CANDIDATES.has(raw):
		return {"ok": true, "difficulty": raw}
	# 未知取值不静默：回落默认档次，并把 WARN 带回给调用方（create 结果里带 warnings + push_warning）。
	return {
		"ok": true,
		"difficulty": DEFAULT_DIFFICULTY,
		"warning": "difficulty 未识别：%s，已回落默认 %s（可用 新手/中级/老手/顶富 或别名 easy/normal/hard）" % [raw, DEFAULT_DIFFICULTY],
	}


# ============================================================ 内部：发牌策略
#
# v3 仅用于校验旧档。v4 不生成候选牌或质量分。
const FIRST_DEAL_POLICY := "classic_first_v3"
const RANDOM_DEAL_POLICY := "classic_random_v4"

func _deal_with_policy(rng: RandomNumberGenerator, difficulty: String, joker_magnet: bool = false, mode := "", previous: Array = []) -> Dictionary:
	if mode not in [Cut.IDS[1], Cut.IDS[2]]:
		var shuffled := _shuffled_deck(rng)
		if joker_magnet:
			place_jokers_in_player_deal(shuffled, rng)
		var seats := [[], [], []]
		var kitty := []
		_split_deck(shuffled, seats, kitty)
		return {"hands": seats, "bottom": kitty, "policy": {
			"difficulty": difficulty, "scoring_basis": RANDOM_DEAL_POLICY,
			"candidate_count": 1, "chosen_index": 0,
		}}
	return _deal_packets(rng, difficulty, joker_magnet, mode, previous)

func _deal_packets(rng: RandomNumberGenerator, difficulty: String, joker_magnet: bool, mode: String, previous: Array) -> Dictionary:
	var candidate_count := int(DIFFICULTY_CANDIDATES.get(difficulty, 1))
	var scores: Array = []
	var npc_scores: Array = []
	var player_scores: Array = []
	var seat_scores: Array = []
	var best_index := 0
	var best_score := 0
	var best_hands: Array = []
	var best_bottom: Array = []
	for index in range(candidate_count):
		var hands: Array = [[], [], []]
		var bottom: Array = []
		var deck := Cut.deal(rng, mode == Cut.IDS[2], previous)
		if joker_magnet:
			place_jokers_in_player_deal(deck, rng)
		_split_deck(deck, hands, bottom)
		var player_quality := _hand_quality(hands[0] as Array)
		var left_quality := _hand_quality(hands[1] as Array)
		var right_quality := _hand_quality(hands[2] as Array)
		var npc_quality := left_quality + right_quality
		var candidate_score := player_quality + npc_quality
		scores.append(candidate_score)
		npc_scores.append(npc_quality)
		player_scores.append(player_quality)
		seat_scores.append([player_quality, left_quality, right_quality])
		if index == 0 or candidate_score > best_score:
			best_index = index
			best_score = candidate_score
			best_hands = hands
			best_bottom = bottom
	return {
		"hands": best_hands,
		"bottom": best_bottom,
		"policy": {
			"difficulty": difficulty,
			"scoring_basis": "all_seats_structure_v2",
			"candidate_count": candidate_count,
			"chosen_index": best_index,
			"scores": scores,
			"npc_scores": npc_scores,
			"player_scores": player_scores,
			"seat_scores": seat_scores,
		},
	}


## 手牌质量分（整数、纯牌面结构）：王/2、炸弹与三张、连张长度、对子结构、大牌集中度，
## 再对小单张做惩罚。越高越好。只用传入的这一手牌，不读别的座位。
func _hand_quality(cards: Array) -> int:
	# Each rank gets a single multiplicity bonus. Overlapping runs compete
	# for the same cards, so credit only the strongest route to fewer turns.
	var counts := PackedInt32Array()
	counts.resize(18)
	for id in cards:
		counts[Cards.rank_of(id)] += 1
	var score := counts[17]*9 + counts[16]*7 + counts[15]*4 + counts[14]*2
	var run := 0
	var pairs := 0
	var triples := 0
	var saved := 0
	var loose := 0
	var wings := 0
	for rank in range(3,16):
		var n := counts[rank]
		match n:
			4,5,6,7,8: score += 16
			3:
				score += 7
				wings += 1
			2: score += 3
			1: loose += int(rank<14)
		if rank == 15: break
		run = run+1 if n>=1 else 0
		pairs = pairs+1 if n>=2 else 0
		triples = triples+1 if n>=3 else 0
		if run>=5: saved=maxi(saved,run-1)
		if pairs>=3: saved=maxi(saved,pairs*2-1)
		if triples>=2: saved=maxi(saved,triples*3-1)
	score += saved*2 - maxi(0, loose-wings)
	# Diminishing returns limit the advantage of concentrating all controls in one seat.
	return score - maxi(0,score-56)/2


func _shuffled_deck(rng: RandomNumberGenerator) -> Array:
	var deck := Cards.make_deck()
	var index := deck.size() - 1
	while index > 0:
		var swap_index := rng.randi_range(0, index)
		var carry: Variant = deck[index]
		deck[index] = deck[swap_index]
		deck[swap_index] = carry
		index -= 1
	return deck


func place_jokers_in_player_deal(deck: Array, rng: RandomNumberGenerator) -> void:
	var targets: Array[int] = []
	var end := 99 if deck.size()==108 else HAND_SIZE * SEAT_COUNT
	for index in range(0, end, SEAT_COUNT):
		if int(deck[index]) % 54 < Cards.JOKER_SMALL_ID:
			targets.append(index)
	for joker in ([52,53,106,107] if deck.size()==108 else [Cards.JOKER_SMALL_ID, Cards.JOKER_BIG_ID]):
		var source := deck.find(joker)
		if source < end and source % SEAT_COUNT == 0:
			continue
		var target: int = targets.pop_at(rng.randi_range(0, targets.size() - 1))
		deck[source] = deck[target]
		deck[target] = joker

func _split_deck(deck: Array, hands: Array, bottom: Array) -> void:
	var end := 99 if deck.size()==108 else HAND_SIZE * SEAT_COUNT
	for deal_index in range(end):
		(hands[deal_index % SEAT_COUNT] as Array).append(int(deck[deal_index]))
	for bottom_index in range(end, deck.size()):
		bottom.append(int(deck[bottom_index]))
	(hands[0] as Array).sort()
	(hands[1] as Array).sort()
	(hands[2] as Array).sort()
	bottom.sort()


## 洗牌流：seed 文本 + round_id 派生（RULES §2.1）。同 seed + 同 round_id 必得同一牌序，
## 同 seed + 不同 round_id 必得不同牌序，与首叫流互不干扰。
func _derive_shuffle_seed(seed_text: String, round_id: String) -> int:
	return _fnv1a("doudizhu-shuffle:" + seed_text + "|" + round_id)


## 首叫座位用独立流（RULES §2.4）：另一条 seed + round_id 派生流，与洗牌流完全独立
## （各自独立状态，互不消耗），保证「查询提示不改变未来发牌」。
## round_id 也必须参与：宿主固定 seed 只换 round_id 时，首叫不能永远是同一个人。
func _derive_bidder_seed(seed_text: String, round_id: String) -> int:
	return _fnv1a("doudizhu-bidder:" + seed_text + "|" + round_id)


## 64 位 FNV-1a，确定性、跨平台、不依赖引擎字符串哈希。
func _fnv1a(text: String) -> int:
	var value := 1469598103934665603
	for index in range(text.length()):
		value = value ^ int(text.unicode_at(index))
		value = (value * 1099511628211) & 0x7FFFFFFFFFFFFFFF
	return value


## 公开事件里的 seed 标识：不可逆摘要，绝不暴露原始 seed（否则等于泄露牌堆顺序）。
func _seed_id(seed_text: String) -> String:
	return seed_text.sha256_text().substr(0, 12)


# ============================================================ 内部：命令指纹

func _fingerprint(command: Dictionary) -> String:
	var parts: Array = []
	parts.append("type=" + str(command.get("type", "")))
	parts.append("seat=" + str(command.get("seat", "")))
	parts.append("rev=" + str(command.get("expected_revision", "")))
	if command.has("score"):
		parts.append("score=" + str(command["score"]))
	if command.has("cards"):
		var cards_value: Variant = command["cards"]
		if typeof(cards_value) == TYPE_ARRAY:
			var sorted: Array = []
			for raw_card in (cards_value as Array):
				if typeof(raw_card) == TYPE_INT:
					sorted.append(int(raw_card))
				else:
					sorted.append(str(raw_card))
			sorted.sort()
			var text_parts: Array = []
			for item in sorted:
				text_parts.append(str(item))
			parts.append("cards=" + ",".join(text_parts))
		else:
			parts.append("cards=" + str(cards_value))
	if command.has("pattern"):
		parts.append("pattern=" + str(command["pattern"]))
	if command.has("main_rank"):
		parts.append("main_rank=" + str(command["main_rank"]))
	return "|".join(parts)


func _fail(code: String, message: String) -> Dictionary:
	var revision := 0
	if _initialized:
		revision = int(_state.revision)
	return {"ok": false, "error": {"code": code, "message": message}, "revision": revision, "events": []}


func _bad(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}


func _is_decimal_string(text: String) -> bool:
	if text.is_empty():
		return false
	var start := 0
	if text.begins_with("-"):
		start = 1
		if text.length() == 1:
			return false
	for index in range(start, text.length()):
		var code := text.unicode_at(index)
		if code < 48 or code > 57:
			return false
	return true


# ============================================================ 内部：规则开关解析

func _resolve_rules(rules_in: Dictionary, multiplier_cap: int) -> Dictionary:
	# 键名与类型一律以规则层 DEFAULT_RULES 为准，session 不维护第二份键表
	# （规则层新增开关时这里自动跟上，不会把 bool 当成 int 拒掉）。
	# 取值回灌 rules.resolved_rules：凡被钳位或回退的取值都算非法，绝不静默接受。
	var raw: Dictionary = rules_in.duplicate(true)
	raw["multiplier_cap"] = multiplier_cap
	var rules: Dictionary = Rules.resolved_rules(raw)
	for key in rules_in.keys():
		var name := String(key)
		if name == "multiplier_cap" or not Rules.DEFAULT_RULES.has(name):
			continue
		var expected: Variant = Rules.DEFAULT_RULES[name]
		var value: Variant = rules_in[key]
		if typeof(value) != typeof(expected):
			return {
				"ok": false,
				"message": "规则开关 %s 类型应为 %s，收到 %s" % [name, type_string(typeof(expected)), type_string(typeof(value))],
			}
		if not _same_json(value, rules[name]):
			return {"ok": false, "message": "规则开关 %s 取值非法（会被钳位或回退）：%s" % [name, str(value)]}
	if int(rules.get("multiplier_cap", 0)) != multiplier_cap:
		return {
			"ok": false,
			"message": "multiplier_cap 超出规则层允许范围，收到 %d" % multiplier_cap,
		}
	return {"ok": true, "rules": rules}


# ============================================================ 内部：快照严格校验
#
# restore 的全部分析都在这个函数里完成：只用局部变量，任何失败都在写回 _state 之前返回，
# 因此「restore 失败不动旧对象」是结构性保证，不靠回滚。

func _check_snapshot(snapshot_value: Variant) -> Dictionary:
	if typeof(snapshot_value) != TYPE_DICTIONARY:
		return _snap_fail("snapshot 必须是 Dictionary")
	var snapshot: Dictionary = snapshot_value

	if not _has_int(snapshot, "schema_version"):
		return _snap_fail("schema_version 缺失或非整数")
	if int(snapshot["schema_version"]) != SCHEMA_VERSION:
		return _snap_fail("schema_version 不受支持：%s" % str(snapshot["schema_version"]))

	if not _has_string(snapshot, "round_id") or String(snapshot["round_id"]) == "":
		return _snap_fail("round_id 必须是非空字符串")
	if not _has_string(snapshot, "ruleset_id") or String(snapshot["ruleset_id"]) == "":
		return _snap_fail("ruleset_id 必须是非空字符串")
	var round_id := String(snapshot["round_id"])
	var ruleset_id := String(snapshot["ruleset_id"])

	if not _has_int(snapshot, "revision") or int(snapshot["revision"]) < 1:
		return _snap_fail("revision 必须是 >= 1 的整数")
	var revision := int(snapshot["revision"])

	if not _has_string(snapshot, "phase"):
		return _snap_fail("phase 必须是字符串")
	var phase := String(snapshot["phase"])
	if phase != PHASE_BIDDING and phase != PHASE_REDEAL and phase != PHASE_PLAYING and phase != PHASE_FINISHED:
		return _snap_fail("phase 非法：%s" % phase)

	if not _has_string(snapshot, "seed") or not _is_decimal_string(String(snapshot["seed"])):
		return _snap_fail("seed 必须是十进制字符串")
	var seed_text := String(snapshot["seed"])

	if not _has_string(snapshot, "rng_shuffle_state") or not _is_decimal_string(String(snapshot["rng_shuffle_state"])):
		return _snap_fail("rng_shuffle_state 必须是十进制字符串")
	if not _has_string(snapshot, "rng_bid_state") or not _is_decimal_string(String(snapshot["rng_bid_state"])):
		return _snap_fail("rng_bid_state 必须是十进制字符串")
	var rng_shuffle := String(snapshot["rng_shuffle_state"]).to_int()
	var rng_bid := String(snapshot["rng_bid_state"]).to_int()

	if not _has_int(snapshot, "starting_bidder"):
		return _snap_fail("starting_bidder 必须是整数")
	var starting_bidder := int(snapshot["starting_bidder"])
	if starting_bidder < 0 or starting_bidder >= SEAT_COUNT:
		return _snap_fail("starting_bidder 越界")
	if not _has_int(snapshot, "starting_bidder_fixed"):
		return _snap_fail("starting_bidder_fixed 必须是整数")
	var starting_bidder_fixed := int(snapshot["starting_bidder_fixed"])
	if starting_bidder_fixed < -1 or starting_bidder_fixed >= SEAT_COUNT:
		return _snap_fail("starting_bidder_fixed 越界")

	if not _has_int(snapshot, "base_stake"):
		return _snap_fail("base_stake 必须是整数")
	if not _has_int(snapshot, "multiplier_cap"):
		return _snap_fail("multiplier_cap 必须是整数")
	var base_stake := int(snapshot["base_stake"])
	var multiplier_cap := int(snapshot["multiplier_cap"])
	var stake_check := Settlement.validate_config(base_stake, multiplier_cap)
	if not bool(stake_check.get("ok", false)):
		return _snap_fail("结算参数无法安全结算")

	if not snapshot.has("rules") or typeof(snapshot["rules"]) != TYPE_DICTIONARY:
		return _snap_fail("rules 必须是 Dictionary")
	var rules_in: Dictionary = snapshot["rules"]
	var rules_check := _resolve_rules(rules_in, multiplier_cap)
	if not bool(rules_check.get("ok", false)):
		return _snap_fail(String(rules_check.get("message", "规则开关非法")))
	var rules: Dictionary = rules_check["rules"]
	var two := ruleset_id == Cut.IDS[2]
	if two: rules.double_deck = true
	var deck_size := 108 if two else DECK_SIZE
	var bottom_size := 9 if two else BOTTOM_SIZE
	if rules.size() != rules_in.size():
		return _snap_fail("规则开关键集合与规范不一致")
	for key in rules.keys():
		if not rules_in.has(key) or not _same_json(rules_in[key], rules[key]):
			return _snap_fail("规则开关 %s 与快照值不一致" % str(key))

	# ---- 难度与发牌策略 ----
	# 快照存的是「实际选中的牌序 + 整张候选打分表」；这里只做一致性校验，
	# 绝不重跑选牌（否则改算法就会让老存档恢复不出同一局，违反 SPEC §9 / CONTRACT §11）。
	if not _has_string(snapshot, "difficulty") or not DIFFICULTY_CANDIDATES.has(String(snapshot["difficulty"])):
		return _snap_fail("difficulty 必须是 新手/中级/老手/顶富")
	var difficulty := String(snapshot["difficulty"])
	if not snapshot.has("deal_policy") or typeof(snapshot["deal_policy"]) != TYPE_DICTIONARY:
		return _snap_fail("deal_policy 必须是 Dictionary")
	var policy_raw: Dictionary = snapshot["deal_policy"]
	if not _has_string(policy_raw, "difficulty") or String(policy_raw["difficulty"]) != difficulty:
		return _snap_fail("deal_policy.difficulty 与顶层 difficulty 不一致")
	var expected_candidates := int(DIFFICULTY_CANDIDATES[difficulty])
	var random_deal: bool = policy_raw.get("scoring_basis","") == RANDOM_DEAL_POLICY
	if random_deal:
		if ruleset_id in [Cut.IDS[1],Cut.IDS[2]] or policy_raw.size() != 4:
			return _snap_fail("随机发牌记录与玩法或字段不符")
		expected_candidates = 1
	if policy_raw.get("scoring_basis","") == FIRST_DEAL_POLICY and (ruleset_id != Cut.IDS[0] or expected_candidates == 1):
		return _snap_fail("经典首副策略与玩法或难度不符")
	if not _has_int(policy_raw, "candidate_count") or int(policy_raw["candidate_count"]) != expected_candidates:
		return _snap_fail("deal_policy.candidate_count 与难度不符（%s 应为 %d）" % [difficulty, expected_candidates])
	if not _has_int(policy_raw, "chosen_index"):
		return _snap_fail("deal_policy.chosen_index 必须是整数")
	var chosen_index := int(policy_raw["chosen_index"])
	if chosen_index < 0 or chosen_index >= expected_candidates:
		return _snap_fail("deal_policy.chosen_index 越界（%d / %d）" % [chosen_index, expected_candidates])
	var deal_policy := {
		"difficulty": difficulty,
		"scoring_basis": str(policy_raw.get("scoring_basis", "npc_minus_player_v0")),
		"candidate_count": expected_candidates,
		"chosen_index": chosen_index,
	}
	if not random_deal:
		var policy_check := _check_policy_scores(policy_raw, expected_candidates, chosen_index)
		if not bool(policy_check.get("ok", false)):
			return _snap_fail(String(policy_check.get("message", "deal_policy 打分明细非法")))
		for key in ["scores","npc_scores","player_scores","seat_scores"]:
			if policy_raw.has(key): deal_policy[key] = policy_raw[key].duplicate(true)

	if not snapshot.has("bids") or typeof(snapshot["bids"]) != TYPE_ARRAY or (snapshot["bids"] as Array).size() != SEAT_COUNT:
		return _snap_fail("bids 必须是 3 元素数组")
	var bids: Array = snapshot["bids"]
	for seat in range(SEAT_COUNT):
		if typeof(bids[seat]) != TYPE_INT:
			return _snap_fail("bids[%d] 必须是整数" % seat)
		if int(bids[seat]) < -1 or int(bids[seat]) > 3:
			return _snap_fail("bids[%d] 越界" % seat)

	if not _has_int(snapshot, "bid_current") or int(snapshot["bid_current"]) < 0 or int(snapshot["bid_current"]) > 3:
		return _snap_fail("bid_current 必须是 0..3 的整数")
	var bid_current := int(snapshot["bid_current"])
	var highest := 0
	for seat in range(SEAT_COUNT):
		if int(bids[seat]) > highest:
			highest = int(bids[seat])
	if bid_current != highest:
		return _snap_fail("bid_current 与 bids 不一致")

	if not _has_int(snapshot, "bid_count") or int(snapshot["bid_count"]) < 0 or int(snapshot["bid_count"]) > SEAT_COUNT:
		return _snap_fail("bid_count 必须是 0..3 的整数")
	var bid_count := int(snapshot["bid_count"])

	# 叫分轮转一致性（所有阶段通用）：从首叫座位起，前 bid_count 个座位必须已表态，其余必须未表态。
	# 注意「叫 3 立即结束」时 bid_count 可以是 1 或 2，不等于三人表态完。
	for offset in range(SEAT_COUNT):
		var rotation_seat := (starting_bidder + offset) % SEAT_COUNT
		var placed := int(bids[rotation_seat]) != -1
		if offset < bid_count and not placed:
			return _snap_fail("已表态座位 %d 的 bids 仍为 -1" % rotation_seat)
		if offset >= bid_count and placed:
			return _snap_fail("未表态座位 %d 的 bids 不应有值" % rotation_seat)

	# ---- 手牌 ----
	if not snapshot.has("hands") or typeof(snapshot["hands"]) != TYPE_ARRAY or (snapshot["hands"] as Array).size() != SEAT_COUNT:
		return _snap_fail("hands 必须是 3 元素数组")
	var hands: Array = []
	var owned := {}
	for seat in range(SEAT_COUNT):
		var hand_value: Variant = (snapshot["hands"] as Array)[seat]
		if typeof(hand_value) != TYPE_ARRAY:
			return _snap_fail("hands[%d] 必须是数组" % seat)
		var hand: Array = []
		var previous_card := -1
		for raw_card in (hand_value as Array):
			if typeof(raw_card) != TYPE_INT:
				return _snap_fail("hands[%d] 含非整数牌 ID" % seat)
			var card_id := int(raw_card)
			if card_id < 0 or card_id > deck_size - 1:
				return _snap_fail("hands[%d] 含越界牌 ID" % seat)
			if card_id <= previous_card:
				return _snap_fail("hands[%d] 必须升序且不重复" % seat)
			previous_card = card_id
			if owned.has(card_id):
				return _snap_fail("牌 %d 出现在多个座位的手牌里" % card_id)
			owned[card_id] = true
			hand.append(card_id)
		hands.append(hand)

	# ---- 底牌 ----
	if not snapshot.has("bottom") or typeof(snapshot["bottom"]) != TYPE_ARRAY or (snapshot["bottom"] as Array).size() != bottom_size:
		return _snap_fail("bottom 必须是 3 元素数组")
	var bottom: Array = []
	var previous_bottom := -1
	for raw_card in (snapshot["bottom"] as Array):
		if typeof(raw_card) != TYPE_INT:
			return _snap_fail("bottom 含非整数牌 ID")
		var card_id := int(raw_card)
		if card_id < 0 or card_id > deck_size - 1:
			return _snap_fail("bottom 含越界牌 ID")
		if card_id <= previous_bottom:
			return _snap_fail("bottom 必须升序且不重复")
		previous_bottom = card_id
		bottom.append(card_id)

	# ---- 地主 / 座位 ----
	if not _has_int(snapshot, "landlord") or int(snapshot["landlord"]) < -1 or int(snapshot["landlord"]) >= SEAT_COUNT:
		return _snap_fail("landlord 必须是 -1..2 的整数")
	var landlord := int(snapshot["landlord"])
	if not _has_int(snapshot, "current_seat") or int(snapshot["current_seat"]) < -1 or int(snapshot["current_seat"]) >= SEAT_COUNT:
		return _snap_fail("current_seat 必须是 -1..2 的整数")
	var current_seat := int(snapshot["current_seat"])

	if not _has_int(snapshot, "pass_streak") or int(snapshot["pass_streak"]) < 0 or int(snapshot["pass_streak"]) > 2:
		return _snap_fail("pass_streak 必须是 0..2 的整数")
	var pass_streak := int(snapshot["pass_streak"])

	if not snapshot.has("plays_count") or typeof(snapshot["plays_count"]) != TYPE_ARRAY or (snapshot["plays_count"] as Array).size() != SEAT_COUNT:
		return _snap_fail("plays_count 必须是 3 元素数组")
	var plays_count: Array = []
	for seat in range(SEAT_COUNT):
		if typeof((snapshot["plays_count"] as Array)[seat]) != TYPE_INT:
			return _snap_fail("plays_count[%d] 必须是整数" % seat)
		if int((snapshot["plays_count"] as Array)[seat]) < 0:
			return _snap_fail("plays_count[%d] 不能为负" % seat)
		plays_count.append(int((snapshot["plays_count"] as Array)[seat]))

	# ---- 公开历史（同时推导已出牌所有权）----
	if not snapshot.has("history") or typeof(snapshot["history"]) != TYPE_ARRAY:
		return _snap_fail("history 必须是数组")
	var history: Array = []
	var played_ids := {}
	var played_per_seat: Array = [0, 0, 0]
	var plays_per_seat: Array = [0, 0, 0]
	var bombs_played := 0
	var rockets_played := 0
	var previous_seq := 0
	var last_play_seat := -1
	var last_play_cards: Array = []
	var trailing_passes := 0
	var expected_actor := landlord
	var replay_target := {}
	var previous_revision := 0
	for entry_value in (snapshot["history"] as Array):
		if typeof(entry_value) != TYPE_DICTIONARY:
			return _snap_fail("history 元素必须是 Dictionary")
		var entry: Dictionary = entry_value
		if not _has_int(entry, "revision") or int(entry["revision"]) < 1 or int(entry["revision"]) > revision:
			return _snap_fail("history.revision 非法")
		if not _has_int(entry, "seq") or int(entry["seq"]) < 1:
			return _snap_fail("history.seq 非法")
		var entry_seq := int(entry["seq"])
		if entry_seq <= previous_seq:
			return _snap_fail("history 的 seq 必须严格递增")
		previous_seq = entry_seq
		if not _has_int(entry, "seat") or int(entry["seat"]) < 0 or int(entry["seat"]) >= SEAT_COUNT:
			return _snap_fail("history.seat 非法")
		var entry_seat := int(entry["seat"])
		if entry_seat != expected_actor or int(entry.revision)<=previous_revision:
			return _snap_fail("出牌历史座次或回合号不连续")
		previous_revision=int(entry.revision)
		expected_actor=(entry_seat+SEAT_COUNT-1)%SEAT_COUNT
		if not entry.has("move") or typeof(entry["move"]) != TYPE_DICTIONARY:
			return _snap_fail("history.move 必须是 Dictionary")
		var move: Dictionary = entry["move"]
		var move_type := String(move.get("type", ""))
		if move_type == "pass":
			if not move.has("cards") or typeof(move["cards"]) != TYPE_ARRAY or not (move["cards"] as Array).is_empty():
				return _snap_fail("pass 记录必须带空 cards")
			if replay_target.is_empty(): return _snap_fail("领出不能过牌")
			trailing_passes += 1
			if trailing_passes==2: replay_target={}
			history.append({
				"revision": int(entry["revision"]),
				"seq": entry_seq,
				"seat": entry_seat,
				"move": {"type": "pass", "cards": []},
			})
			continue
		if move_type != "play":
			return _snap_fail("history.move.type 非法")
		if not move.has("cards") or typeof(move["cards"]) != TYPE_ARRAY or (move["cards"] as Array).is_empty():
			return _snap_fail("play 记录必须带非空 cards")
		var pattern := String(move.get("pattern", ""))
		if not Rules.PATTERNS.has(pattern):
			return _snap_fail("history 含未知牌型")
		if not _has_int(move, "main_rank") or not _has_int(move, "card_count"):
			return _snap_fail("history.move 缺少整数 main_rank/card_count")
		var cards: Array = []
		for raw_card in (move["cards"] as Array):
			if typeof(raw_card) != TYPE_INT:
				return _snap_fail("history 含非整数牌 ID")
			var card_id := int(raw_card)
			if card_id < 0 or card_id > deck_size - 1:
				return _snap_fail("history 含越界牌 ID")
			if played_ids.has(card_id):
				return _snap_fail("牌 %d 在 history 里被打出两次" % card_id)
			if entry_seat!=landlord and bottom.has(card_id):
				return _snap_fail("底牌只能由地主打出")
			played_ids[card_id] = true
			cards.append(card_id)
		cards.sort()
		if not Rules.beats(move,replay_target,rules):
			return _snap_fail("历史牌型、主点数或压牌顺序非法")
		replay_target=move
		if int(move["card_count"]) != cards.size():
			return _snap_fail("history.move.card_count 与 cards 长度不符")
		played_per_seat[entry_seat] = int(played_per_seat[entry_seat]) + cards.size()
		plays_per_seat[entry_seat] = int(plays_per_seat[entry_seat]) + 1
		if pattern == "bomb":
			bombs_played += 1
		elif pattern == "rocket":
			rockets_played += 1
		last_play_seat = entry_seat
		last_play_cards = cards
		trailing_passes = 0
		history.append({
			"revision": int(entry["revision"]),
			"seq": entry_seq,
			"seat": entry_seat,
			"move": {
				"type": "play",
				"cards": cards,
				"pattern": pattern,
				"main_rank": int(move["main_rank"]),
				"chain_length": int(move.get("chain_length", 1)) if _has_int(move, "chain_length") else 1,
				"card_count": cards.size(),
			},
		})

	if phase==PHASE_PLAYING and current_seat!=expected_actor:
		return _snap_fail("当前座次与最后一次动作不符")
	if not _has_int(snapshot, "last_seq") or int(snapshot["last_seq"]) < 0:
		return _snap_fail("last_seq 必须是 >= 0 的整数")
	var last_seq := int(snapshot["last_seq"])
	if previous_seq > last_seq:
		return _snap_fail("history.seq 超过 last_seq")

	# ---- 胜利/倍率来源 ----
	if not snapshot.has("finished") or typeof(snapshot["finished"]) != TYPE_BOOL:
		return _snap_fail("finished 必须是 bool")
	if not snapshot.has("spring") or typeof(snapshot["spring"]) != TYPE_BOOL:
		return _snap_fail("spring 必须是 bool")
	if not snapshot.has("anti_spring") or typeof(snapshot["anti_spring"]) != TYPE_BOOL:
		return _snap_fail("anti_spring 必须是 bool")
	if not snapshot.has("cap_notified") or typeof(snapshot["cap_notified"]) != TYPE_BOOL:
		return _snap_fail("cap_notified 必须是 bool")
	if not _has_string(snapshot, "winner_side"):
		return _snap_fail("winner_side 必须是字符串")
	if not _has_int(snapshot, "bomb_count") or int(snapshot["bomb_count"]) < 0:
		return _snap_fail("bomb_count 必须是 >= 0 的整数")
	if not _has_int(snapshot, "rocket_count") or int(snapshot["rocket_count"]) < 0:
		return _snap_fail("rocket_count 必须是 >= 0 的整数")
	if not _has_int(snapshot, "multiplier") or int(snapshot["multiplier"]) < 1:
		return _snap_fail("multiplier 必须是 >= 1 的整数")
	var finished := bool(snapshot["finished"])
	var spring := bool(snapshot["spring"])
	var anti_spring := bool(snapshot["anti_spring"])
	var cap_notified := bool(snapshot["cap_notified"])
	var winner_side := String(snapshot["winner_side"])
	var bomb_count := int(snapshot["bomb_count"])
	var rocket_count := int(snapshot["rocket_count"])
	var multiplier_value := int(snapshot["multiplier"])

	if bomb_count != bombs_played or rocket_count != rockets_played:
		return _snap_fail("bomb_count/rocket_count 与 history 不符")
	if winner_side != "" and winner_side != SIDE_LANDLORD and winner_side != SIDE_FARMERS:
		return _snap_fail("winner_side 非法")

	# ---- 54 张所有权 ----
	if landlord < 0:
		# 叫分阶段：手牌 51 + 底牌 3 = 54，底牌是独立牌区
		if not played_ids.is_empty():
			return _snap_fail("叫分阶段不应存在已出牌")
		for card_id in bottom:
			if owned.has(card_id):
				return _snap_fail("底牌 %d 同时出现在手牌里" % int(card_id))
		if owned.size() + bottom.size() != deck_size:
			return _snap_fail("手牌 %d 张 + 底牌 %d 张 与牌堆总数不符" % [owned.size(), bottom.size()])
	else:
		# 地主取底后：底牌只是公开身份引用，不再是独立牌区（SPEC §9）
		if owned.size() + played_ids.size() != deck_size:
			return _snap_fail("手牌 %d 张 + 已出牌 %d 张 与牌堆总数不符" % [owned.size(), played_ids.size()])
		for card_id in bottom:
			if owned.has(card_id):
				if not (hands[landlord] as Array).has(int(card_id)):
					return _snap_fail("底牌 %d 不在地主手里" % int(card_id))
			elif not played_ids.has(card_id):
				return _snap_fail("底牌 %d 既不在手牌也未打出" % int(card_id))

	for seat in range(SEAT_COUNT):
		var expected_size := (33 if two else HAND_SIZE) - int(played_per_seat[seat])
		if seat == landlord:
			expected_size += bottom_size
		if (hands[seat] as Array).size() != expected_size:
			return _snap_fail("座位 %d 手牌 %d 张与出牌记录不符（应为 %d）" % [seat, (hands[seat] as Array).size(), expected_size])
		if int(plays_count[seat]) != int(plays_per_seat[seat]):
			return _snap_fail("座位 %d plays_count 与 history 不符" % seat)

	# ---- target ----
	if not snapshot.has("target") or typeof(snapshot["target"]) != TYPE_DICTIONARY:
		return _snap_fail("target 必须是 Dictionary")
	var target: Dictionary = snapshot["target"]
	if not _has_int(snapshot, "target_seat") or int(snapshot["target_seat"]) < -1 or int(snapshot["target_seat"]) >= SEAT_COUNT:
		return _snap_fail("target_seat 必须是 -1..2 的整数")
	var target_seat := int(snapshot["target_seat"])
	if target.is_empty()!=replay_target.is_empty():
		return _snap_fail("待压制牌与历史牌权不符")
	if not target.is_empty():
		for field in ["pattern","main_rank","chain_length","card_count"]:
			if target.get(field)!=replay_target.get(field):
				return _snap_fail("待压制牌与历史牌型不符")
	if target.is_empty():
		if target_seat != -1:
			return _snap_fail("target 为空时 target_seat 必须是 -1")
	else:
		if target_seat < 0:
			return _snap_fail("target 非空时 target_seat 必须是 0..2")
		if String(target.get("type", "")) != "play":
			return _snap_fail("target 必须是 play")
		if not Rules.PATTERNS.has(String(target.get("pattern", ""))):
			return _snap_fail("target 含未知牌型")
		if not target.has("cards") or typeof(target["cards"]) != TYPE_ARRAY:
			return _snap_fail("target.cards 必须是数组")
		var target_cards: Array = []
		for raw_card in (target["cards"] as Array):
			if typeof(raw_card) != TYPE_INT or not played_ids.has(int(raw_card)):
				return _snap_fail("target.cards 必须都是已打出的牌")
			target_cards.append(int(raw_card))
		target_cards.sort()
		if last_play_seat != target_seat or not _same_int_array(target_cards, last_play_cards):
			return _snap_fail("target 必须等于最后一次成功出牌")

	# ---- 阶段自洽 ----
	if trailing_passes > 2:
		return _snap_fail("history 末尾连续 pass 超过 2 次")
	if trailing_passes == 2:
		if pass_streak != 0 or not target.is_empty():
			return _snap_fail("两次 pass 后必须已清轮")
	elif trailing_passes == 1:
		if pass_streak != 1 or target.is_empty():
			return _snap_fail("一个 pass 后 pass_streak 必须为 1 且仍有 target")
	elif pass_streak != 0:
		return _snap_fail("无尾随 pass 时 pass_streak 必须为 0")

	match phase:
		PHASE_BIDDING:
			if landlord != -1 or finished:
				return _snap_fail("bidding 阶段不应有地主或终局标记")
			if bid_count < 0 or bid_count >= SEAT_COUNT:
				return _snap_fail("bidding 阶段 bid_count 必须在 0..2")
			if current_seat != (starting_bidder + bid_count) % SEAT_COUNT:
				return _snap_fail("bidding 阶段 current_seat 与叫分进度不符")
			if not history.is_empty():
				return _snap_fail("bidding 阶段不应有出牌历史")
		PHASE_REDEAL:
			if landlord != -1 or finished:
				return _snap_fail("redeal_pending 阶段不应有地主或终局标记")
			if bid_count != SEAT_COUNT or bid_current != 0:
				return _snap_fail("redeal_pending 必须三人全不叫")
			for seat in range(SEAT_COUNT):
				if int(bids[seat]) != 0:
					return _snap_fail("redeal_pending 的 bids 必须全为 0")
			if current_seat != -1:
				return _snap_fail("redeal_pending 阶段 current_seat 必须为 -1")
			if not history.is_empty():
				return _snap_fail("redeal_pending 阶段不应有出牌历史")
			if winner_side != "":
				return _snap_fail("redeal_pending 阶段 winner_side 必须为空")
		PHASE_PLAYING:
			if landlord < 0 or landlord >= SEAT_COUNT:
				return _snap_fail("playing 阶段必须有地主")
			if finished:
				return _snap_fail("playing 阶段不应 finished")
			if bid_current < 1:
				return _snap_fail("playing 阶段必须已有叫分")
			if bid_current != 3 and bid_count != SEAT_COUNT:
				return _snap_fail("playing 阶段叫分未结束（既非叫满 3，也未三人表态）")
			if current_seat < 0:
				return _snap_fail("playing 阶段 current_seat 必须是 0..2")
			if _best_bid_seat(bids, bid_current) != landlord:
				return _snap_fail("地主必须是叫分最高者")
			if winner_side != "":
				return _snap_fail("playing 阶段 winner_side 必须为空")
		PHASE_FINISHED:
			if not finished:
				return _snap_fail("finished 阶段 finished 必须为 true")
			if landlord < 0 or landlord >= SEAT_COUNT:
				return _snap_fail("finished 阶段必须有地主")
			if current_seat != -1:
				return _snap_fail("finished 阶段 current_seat 必须为 -1")
			if winner_side == "":
				return _snap_fail("finished 阶段 winner_side 不能为空")
			if bid_current < 1:
				return _snap_fail("finished 阶段必须已有叫分")
			if bid_current != 3 and bid_count != SEAT_COUNT:
				return _snap_fail("finished 阶段叫分未结束（既非叫满 3，也未三人表态）")
			if _best_bid_seat(bids, bid_current) != landlord:
				return _snap_fail("地主必须是叫分最高者")
			if winner_side == SIDE_LANDLORD:
				if not (hands[landlord] as Array).is_empty():
					return _snap_fail("地主胜时地主手牌必须已出完")
			else:
				var farmer_empty := false
				for seat in range(SEAT_COUNT):
					if seat != landlord and (hands[seat] as Array).is_empty():
						farmer_empty = true
				if not farmer_empty:
					return _snap_fail("农民胜时至少一位农民手牌必须已出完")

	# ---- 春天 / 反春自洽 ----
	var spring_expected := false
	var anti_expected := false
	if phase == PHASE_FINISHED:
		if winner_side == SIDE_LANDLORD and bool(rules.get("spring_enabled", true)):
			spring_expected = true
			for seat in range(SEAT_COUNT):
				if seat != landlord and int(plays_count[seat]) != 0:
					spring_expected = false
		if winner_side == SIDE_FARMERS and bool(rules.get("anti_spring_enabled", true)):
			anti_expected = int(plays_count[landlord]) == 1
	if spring != spring_expected:
		return _snap_fail("spring 与 plays_count 不符")
	if anti_spring != anti_expected:
		return _snap_fail("anti_spring 与 plays_count 不符")

	# ---- 倍率 ----
	var effective_bid := bid_current
	if effective_bid < 1:
		effective_bid = 1
	var expected_multiplier := Settlement.multiplier(effective_bid, bomb_count, rocket_count, spring, anti_spring, multiplier_cap)
	if multiplier_value != expected_multiplier:
		return _snap_fail("multiplier 与倍率来源不符（应为 %d）" % expected_multiplier)

	# ---- 结算 ----
	if not snapshot.has("settlement") or typeof(snapshot["settlement"]) != TYPE_DICTIONARY:
		return _snap_fail("settlement 必须是 Dictionary")
	var settlement_stored: Dictionary = snapshot["settlement"]
	if phase != PHASE_FINISHED:
		if not settlement_stored.is_empty():
			return _snap_fail("未终局不应有结算")
	else:
		var expected_settlement := Settlement.compute(
			round_id, winner_side, landlord, base_stake, bid_current, multiplier_value,
			Settlement.breakdown(effective_bid, bomb_count, rocket_count, spring, anti_spring, multiplier_cap)
		)
		if settlement_stored.size() != expected_settlement.size():
			return _snap_fail("结算键集合与规范不一致")
		for key in expected_settlement.keys():
			if not settlement_stored.has(key) or not _same_json(settlement_stored[key], expected_settlement[key]):
				return _snap_fail("结算字段 %s 与重算结果不符" % str(key))
		if not Settlement.is_zero_sum(settlement_stored["seat_deltas"]):
			return _snap_fail("seat_deltas 不满足零和")

	# ---- 去重表 ----
	if not snapshot.has("dedup") or typeof(snapshot["dedup"]) != TYPE_DICTIONARY:
		return _snap_fail("dedup 必须是 Dictionary")
	var dedup: Dictionary = {}
	for key in (snapshot["dedup"] as Dictionary).keys():
		if typeof(key) != TYPE_STRING or String(key) == "":
			return _snap_fail("dedup 的键必须是非空字符串")
		var record_value: Variant = (snapshot["dedup"] as Dictionary)[key]
		if typeof(record_value) != TYPE_DICTIONARY:
			return _snap_fail("dedup 记录必须是 Dictionary")
		var record: Dictionary = record_value
		if not _has_string(record, "fingerprint"):
			return _snap_fail("dedup 记录缺少 fingerprint")
		if not record.has("result") or typeof(record["result"]) != TYPE_DICTIONARY:
			return _snap_fail("dedup 记录缺少 result")
		var result: Dictionary = record["result"]
		if typeof(result.get("ok")) != TYPE_BOOL or not bool(result["ok"]):
			return _snap_fail("dedup 记录必须是成功结果")
		if not _has_int(result, "revision") or not result.has("events") or typeof(result["events"]) != TYPE_ARRAY:
			return _snap_fail("dedup 记录的 result 结构非法")
		dedup[String(key)] = {
			"fingerprint": String(record["fingerprint"]),
			"result": (result as Dictionary).duplicate(true),
		}

	var new_state := {
		"schema_version": SCHEMA_VERSION,
		"round_id": round_id,
		"ruleset_id": ruleset_id,
		"revision": revision,
		"phase": phase,
		"seed": seed_text,
		"rng_shuffle_state": str(rng_shuffle),
		"rng_bid_state": str(rng_bid),
		"difficulty": difficulty,
		"joker_magnet": snapshot.get("joker_magnet", false) == true,
		"deal_policy": deal_policy,
		"starting_bidder": starting_bidder,
		"starting_bidder_fixed": starting_bidder_fixed,
		"bid_count": bid_count,
		"bids": bids.duplicate(),
		"bid_current": bid_current,
		"hands": hands,
		"bottom": bottom,
		"landlord": landlord,
		"current_seat": current_seat,
		"target": target.duplicate(true),
		"target_seat": target_seat,
		"pass_streak": pass_streak,
		"plays_count": plays_count,
		"history": history,
		"bomb_count": bomb_count,
		"rocket_count": rocket_count,
		"spring": spring,
		"anti_spring": anti_spring,
		"cap_notified": cap_notified,
		"multiplier": multiplier_value,
		"base_stake": base_stake,
		"multiplier_cap": multiplier_cap,
		"rules": rules,
		"finished": finished,
		"winner_side": winner_side,
		"settlement": settlement_stored.duplicate(true),
		"last_seq": last_seq,
		"dedup": dedup,
	}
	return {"ok": true, "state": new_state, "rng_shuffle": str(rng_shuffle), "rng_bid": str(rng_bid)}


func _snap_fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}


## 校验候选打分表：三张表长度都等于候选数、全是整数、scores[i] == npc[i] - player[i]，
## 且 chosen_index 必须正好是最高分（并列取先出现者，与发牌时同一口径）。
func _check_policy_scores(policy: Dictionary, candidate_count: int, chosen_index: int) -> Dictionary:
	for key in ["scores", "npc_scores", "player_scores"]:
		if not policy.has(key) or typeof(policy[key]) != TYPE_ARRAY:
			return {"ok": false, "message": "deal_policy.%s 必须是数组" % key}
		var values: Array = policy[key]
		if values.size() != candidate_count:
			return {"ok": false, "message": "deal_policy.%s 长度必须等于候选数 %d" % [key, candidate_count]}
		for item in values:
			if typeof(item) != TYPE_INT:
				return {"ok": false, "message": "deal_policy.%s 必须全是整数" % key}
	var scores: Array = policy["scores"]
	var npc_scores: Array = policy["npc_scores"]
	var player_scores: Array = policy["player_scores"]
	var scoring_basis := str(policy.get("scoring_basis", "npc_minus_player_v0"))
	var seat_scores: Array = policy.get("seat_scores", [])
	if scoring_basis in ["all_seats_quality_v1","all_seats_structure_v2",FIRST_DEAL_POLICY] and seat_scores.size() != candidate_count:
		return {"ok": false, "message": "deal_policy.seat_scores 长度必须等于候选数 %d" % candidate_count}
	if scoring_basis not in ["npc_minus_player_v0", "all_seats_quality_v1", "all_seats_structure_v2", FIRST_DEAL_POLICY]:
		return {"ok": false, "message": "deal_policy.scoring_basis 不支持"}
	var best_index := 0
	for index in range(scores.size()):
		if scoring_basis == "npc_minus_player_v0":
			if int(scores[index]) != int(npc_scores[index]) - int(player_scores[index]):
				return {"ok": false, "message": "deal_policy.scores[%d] 与旧版 npc/player 分不符" % index}
		else:
			var seats: Variant=seat_scores[index]
			if typeof(seats)!=TYPE_ARRAY or seats.size()!=3:
				return {"ok": false, "message": "deal_policy.seat_scores[%d] 必须含三个整数" % index}
			for seat_score in seats:
				if typeof(seat_score)!=TYPE_INT:
					return {"ok": false, "message": "deal_policy.seat_scores[%d] 必须含三个整数" % index}
			if int(scores[index]) != int(seats[0])+int(seats[1])+int(seats[2]) or int(player_scores[index])!=int(seats[0]) or int(npc_scores[index])!=int(seats[1])+int(seats[2]):
				return {"ok": false, "message": "deal_policy.scores[%d] 与三座质量分不符" % index}
		if int(scores[index]) > int(scores[best_index]):
			best_index = index
	if scoring_basis == FIRST_DEAL_POLICY:
		if chosen_index != 0:
			return {"ok":false, "message":"经典首副策略只能使用第 1 副"}
	elif best_index != chosen_index:
		return {"ok": false, "message": "deal_policy.chosen_index 不是最高分候选（应为 %d）" % best_index}
	return {"ok": true}


func _has_int(source: Dictionary, key: String) -> bool:
	return source.has(key) and typeof(source[key]) == TYPE_INT


func _has_string(source: Dictionary, key: String) -> bool:
	return source.has(key) and typeof(source[key]) == TYPE_STRING


func _same_json(left: Variant, right: Variant) -> bool:
	return JSON.stringify(left) == JSON.stringify(right)


func _same_int_array(left: Array, right: Array) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		if int(left[index]) != int(right[index]):
			return false
	return true
