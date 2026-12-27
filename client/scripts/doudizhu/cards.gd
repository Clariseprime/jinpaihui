extends RefCounted
## cards.gd — 牌 ID 编解码、点/花色、造牌堆、排序、合法性检查。
##
## 编码（SPEC_v1 §3.1，INTERNAL_API §0）：
##   card_id 0..53；双副牌第二副为 54..107，先取模再解码。
##     0..51 普通牌：rank_index = card_id >> 2（整除 4；0=3,1=4,...11=A,12=2）
##                   suit_index = card_id & 3（0 黑桃,1 红桃,2 梅花,3 方块）
##     52 小王，53 大王
##   rank 值域：3..15 为普通点数（11=J,12=Q,13=K,14=A,15=2），16 小王，17 大王。
##   花色只影响展示与物理组合数量，不影响强弱。
##
## 约束：本文件不含任何可变静态状态，全部 static 纯函数；所有返回值为新构造对象。

const RANK_MIN: int = 3
const RANK_MAX: int = 17
## deck_summary.counts 固定槽位数（Q1：下标 = rank）
const RANK_SLOTS: int = 18
const DECK_SIZE: int = 54
const JOKER_SMALL_ID: int = 52
const JOKER_BIG_ID: int = 53
const JOKER_SMALL_RANK: int = 16
const JOKER_BIG_RANK: int = 17
const SUITS_PER_RANK: int = 4
## 普通点数上界（2 的最高点数）；16/17 为王，不参与四张同点
const ORDINARY_RANK_MAX: int = 15

const ERR_INVALID_CARD: String = "INVALID_CARD"

const _LABELS: Array = [
	"", "", "",
	"3", "4", "5", "6", "7", "8", "9", "10",
	"J", "Q", "K", "A", "2",
	"小王", "大王",
]


## card_id -> rank（3..17）；非法输入 -1。
static func rank_of(card_id: int) -> int:
	if card_id < 0 or card_id > 2 * DECK_SIZE - 1:
		return -1
	card_id %= DECK_SIZE
	if card_id == JOKER_SMALL_ID:
		return JOKER_SMALL_RANK
	if card_id == JOKER_BIG_ID:
		return JOKER_BIG_RANK
	return (card_id >> 2) + 3


## card_id -> suit（0..3）；王或非法输入 -1。
static func suit_of(card_id: int) -> int:
	if card_id < 0 or card_id > 2 * DECK_SIZE - 1:
		return -1
	card_id %= DECK_SIZE
	if card_id >= JOKER_SMALL_ID:
		return -1
	return card_id & 3


static func is_valid_card(card_id: int) -> bool:
	return card_id >= 0 and card_id < 2 * DECK_SIZE


static func is_joker_rank(rank: int) -> bool:
	return rank == JOKER_SMALL_RANK or rank == JOKER_BIG_RANK


## 该点数在 54 张牌堆里的总张数：普通点数 4，王 1，非法 0。
static func rank_total(rank: int) -> int:
	if rank >= RANK_MIN and rank <= ORDINARY_RANK_MAX:
		return SUITS_PER_RANK
	if is_joker_rank(rank):
		return 1
	return 0


## 升序 int 数组 [0..53]。
static func make_deck() -> Array:
	var deck: Array = []
	deck.resize(DECK_SIZE)
	for i in range(DECK_SIZE):
		deck[i] = i
	return deck


## 升序 int 数组；非法项（非整数、小数、越界、非数值类型）直接剔除。
## 注意：本函数只做过滤 + 排序，不去重——重复 ID 由 deck_summary / classify 报错。
static func sort_cards(cards: Array) -> Array:
	var out: Array = []
	if typeof(cards) != TYPE_ARRAY:
		return out
	for raw in cards:
		var id: int = to_card_id(raw)
		if id >= 0:
			out.append(id)
	out.sort()
	return out


## 点数标签；非法 rank 返回空串。
static func rank_label(rank: int) -> String:
	if rank < RANK_MIN or rank > RANK_MAX:
		return ""
	return String(_LABELS[rank])


## 宽松转 int：只接受整数或"值等于其整数"的有限浮点（JSON 往返后是 float）。
## 其余一律 -1，绝不截断 3.7 这种输入。
static func to_card_id(raw: Variant) -> int:
	var t: int = typeof(raw)
	if t == TYPE_INT:
		var iv: int = raw
		if iv >= 0 and iv < 2 * DECK_SIZE:
			return iv
		return -1
	if t == TYPE_FLOAT:
		var fv: float = raw
		if not is_finite(fv):
			return -1
		if fv != floor(fv):
			return -1
		var fi: int = int(fv)
		if fi >= 0 and fi < 2 * DECK_SIZE:
			return fi
		return -1
	return -1


## 牌组统计 + 合法性检查。
## 返回 {ok: bool, error: Dictionary|null, counts: Array}
## counts 固定 18 槽，下标即 rank：0..2 恒为 0，3..17 为该点数张数（王各 1 张）。
## 负责发现：非法 ID / 非整数（含小数、越界、非数值类型）、重复 ID、超量（普通 >4、王 >1）。
static func deck_summary(cards: Array, two := false) -> Dictionary:
	var counts: Array = []
	counts.resize(RANK_SLOTS)
	for i in range(RANK_SLOTS):
		counts[i] = 0
	if typeof(cards) != TYPE_ARRAY:
		return _summary_error(counts, ERR_INVALID_CARD, "cards 不是数组")
	var seen: Dictionary = {}
	for raw in cards:
		var id: int = to_card_id(raw)
		if id < 0 or (not two and id >= DECK_SIZE):
			return _summary_error(counts, ERR_INVALID_CARD, "非法 card_id: %s" % str(raw))
		if seen.has(id):
			return _summary_error(
				counts, ERR_INVALID_CARD,
				"重复 card_id: %d（'%s'）" % [id, rank_label(rank_of(id))]
			)
		seen[id] = true
		var rank: int = rank_of(id)
		counts[rank] = int(counts[rank]) + 1
		if int(counts[rank]) > rank_total(rank) * (2 if two else 1):
			return _summary_error(
				counts, ERR_INVALID_CARD,
				"点数 %s 超量: %d 张（上限 %d）" % [
					rank_label(rank), int(counts[rank]), rank_total(rank)
				]
			)
	return {"ok": true, "error": null, "counts": counts}


static func _summary_error(counts: Array, code: String, message: String) -> Dictionary:
	return {
		"ok": false,
		"error": {"code": code, "message": message},
		"counts": counts,
	}
