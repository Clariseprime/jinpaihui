extends RefCounted
## 公开信息记牌器（SPEC §3.3 / §7，INTERNAL_API §5）。
##
## build() 是纯函数：只读 observation，不读私有快照、不访问对手手牌、无全局状态。
## 同一观察必然得到同一输出；快照恢复/回放后结果一致。
##
## 口径：
##   unseen        = total - own - public_played - known_opponent
##   outside_total = total - own - public_played
##   total：普通点数 4 张；小王、大王各 1 张。
##   own：自己手里的牌（自己当地主时底牌已在手牌里，只算 own，不重复减 known_opponent）。
##   public_played：history 里所有已打出的牌，按牌 ID 消重，同一张牌只减一次。
##   known_opponent：已公开、仍在地主手里的底牌（自己不是地主时）；打出后转入 public_played。
##   计数不允许为负，异常输入一律 clamp 到 0。

# 牌逻辑与 rank 常量一律走 cards.gd 的公开契约（INTERNAL_API §1），本文件不重复维护。
const Cards := preload("res://scripts/doudizhu/cards.gd")

## INTERNAL_API §7 追加裁定：观察结构非法一律 INVALID_OBSERVATION；
## INVALID_CONFIG 只用于 create 的配置错误。
const ERROR_INVALID_OBSERVATION := "INVALID_OBSERVATION"


## 某个点数的总张数：普通点数 4，王各 1，其余 0。是否算"王"交给 cards.gd 判定。
static func total_of_rank(rank: int) -> int:
	if Cards.is_joker_rank(rank):
		return 1
	# 普通点数上界 = 大王 rank - 2（17 - 2 = 15，即"2"）；§1 未单列普通上界，用 RANK_MAX 推导。
	if rank >= Cards.RANK_MIN and rank <= Cards.RANK_MAX - 2:
		return Cards.SUITS_PER_RANK
	return 0


static func build(observation: Dictionary) -> Dictionary:
	var hand_value: Variant = observation.get("hand", [])
	if typeof(hand_value) != TYPE_ARRAY:
		return _fail("observation.hand 必须是数组")
	var history_value: Variant = observation.get("history", [])
	if typeof(history_value) != TYPE_ARRAY:
		return _fail("observation.history 必须是数组")
	var bottom_value: Variant = observation.get("bottom_cards", [])
	if typeof(bottom_value) != TYPE_ARRAY:
		return _fail("observation.bottom_cards 必须是数组")

	var hand: Array = hand_value as Array
	var history: Array = history_value as Array
	var bottom: Array = bottom_value as Array

	var viewer_seat := _as_int(observation.get("viewer_seat", -1), -1)
	var landlord := _as_int(observation.get("landlord", -1), -1)

	var own_counts := {}
	for raw_card in hand:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		var rank := Cards.rank_of(card_id)
		own_counts[rank] = int(own_counts.get(rank, 0)) + 1

	# 已打出的牌：按牌 ID 消重，重复/重放历史不得二次扣减。
	var played_ids := {}
	for raw_entry in history:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var move_value: Variant = entry.get("move", {})
		if typeof(move_value) != TYPE_DICTIONARY:
			continue
		var move: Dictionary = move_value as Dictionary
		if String(move.get("type", "")) != "play":
			continue
		var cards_value: Variant = move.get("cards", [])
		if typeof(cards_value) != TYPE_ARRAY:
			continue
		var cards: Array = cards_value as Array
		for raw_card in cards:
			var card_id := _as_card_id(raw_card)
			if card_id < 0:
				continue
			played_ids[card_id] = true

	var played_counts := {}
	for raw_id in played_ids.keys():
		var rank := Cards.rank_of(int(raw_id))
		if rank < 0:
			continue
		played_counts[rank] = int(played_counts.get(rank, 0)) + 1

	# 公开底牌的归属：只有叫分结束（landlord >= 0）、自己不是地主时，对手手里还有已知牌。
	var known_counts := {}
	if landlord >= 0 and viewer_seat != landlord:
		var seen_bottom := {}
		for raw_card in bottom:
			var card_id := _as_card_id(raw_card)
			if card_id < 0:
				continue
			if seen_bottom.has(card_id):
				continue
			seen_bottom[card_id] = true
			if played_ids.has(card_id):
				continue  # 已打出：归 public_played，只减一次
			var rank := Cards.rank_of(card_id)
			known_counts[rank] = int(known_counts.get(rank, 0)) + 1

	var ranks: Array = []
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		var total := total_of_rank(rank) * (2 if observation.get("ruleset_id","")=="cut_double_v1" else 1)
		var own := int(own_counts.get(rank, 0))
		var played := int(played_counts.get(rank, 0))
		var known := int(known_counts.get(rank, 0))
		var unseen := total - own - played - known
		if unseen < 0:
			unseen = 0
		var outside := total - own - played
		if outside < 0:
			outside = 0
		ranks.append({
			"rank": rank,
			"total": total,
			"own": own,
			"public_played": played,
			"known_opponent": known,
			"unseen": unseen,
			"outside_total": outside,
		})

	return {"ok": true, "error": null, "ranks": ranks}


static func _fail(message: String) -> Dictionary:
	return {
		"ok": false,
		"error": {"code": ERROR_INVALID_OBSERVATION, "message": message},
		"ranks": [],
	}


## JSON 往返容错（int / 整值 float）→ 合法 card_id；牌合法性判定交给 cards.gd。
static func _as_card_id(raw_card: Variant) -> int:
	var candidate := -1
	if typeof(raw_card) == TYPE_INT:
		candidate = int(raw_card)
	elif typeof(raw_card) == TYPE_FLOAT:
		var value := float(raw_card)
		if is_finite(value) and value == floor(value):
			candidate = int(value)
	if candidate >= 0 and Cards.is_valid_card(candidate):
		return candidate
	return -1


static func _as_int(raw_value: Variant, fallback: int) -> int:
	if typeof(raw_value) == TYPE_INT:
		return int(raw_value)
	if typeof(raw_value) == TYPE_FLOAT:
		var value := float(raw_value)
		if value == floor(value):
			return int(value)
	return fallback
