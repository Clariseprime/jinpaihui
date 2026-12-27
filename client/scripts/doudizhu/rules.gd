extends RefCounted
## rules.gd — 斗地主规则层：14 种牌型识别、比较、合法动作枚举、服务端 normalize。
##
## 接口以 docs/doudizhu/INTERNAL_API.md §2 为准；`rules` 为可选尾参（Q6），本文件
## **不含任何可变静态状态**，规则开关每次调用现场解析，restore 后不会漂移。
##
## 口径默认值见 RULES.md §11；本文件 `resolved_rules()` 是唯一解析入口。

const Cards := preload("res://scripts/doudizhu/cards.gd")

## 顺序即是 classify 的排序主键，也是外部枚举顺序。
const PATTERNS: Array = [
	"single",
	"pair",
	"triple",
	"triple_single",
	"triple_pair",
	"straight",
	"pair_chain",
	"triple_chain",
	"airplane_single",
	"airplane_pair",
	"four_two_single",
	"four_two_pair",
	"bomb",
	"rocket",
]

## INTERNAL_API §7 统一错误码（19 条，顺序与 §7 一致），由规则层定义、其他模块 preload 引用。
## 末三条仅 AI/记牌器使用，规则层自身不产生，但必须登记在同一张表里（不允许模块内自造）。
const ERROR_CODES: Array = [
	"INVALID_PHASE",
	"NOT_YOUR_TURN",
	"STALE_REVISION",
	"INVALID_CARD",
	"CARD_NOT_OWNED",
	"INVALID_PATTERN",
	"CANNOT_BEAT",
	"PASS_NOT_ALLOWED",
	"INVALID_BID",
	"UNKNOWN_COMMAND",
	"COMMAND_CONFLICT",
	"INVALID_SNAPSHOT",
	"NOT_INITIALIZED",
	"INVALID_CONFIG",
	"NOT_FINISHED",
	"INVALID_SEAT",
	"UNSUPPORTED_DIFFICULTY",
	"INVALID_OBSERVATION",
	"NO_LEGAL_ACTION",
]

## 连体主体的点数范围：3..A（不含 2=15、不含王 16/17）。
const CHAIN_RANK_MIN: int = 3
const CHAIN_RANK_MAX: int = 14
## 3..A 共 12 个点数，即任何连体的最大长度。
const MAX_CHAIN_LEN: int = 12

## 规则开关默认值（RULES.md §11）。未知键忽略且不改行为。
const DEFAULT_RULES: Dictionary = {
	"multiplier_cap": 1024,
	"spring_enabled": true,
	"anti_spring_enabled": true,
	"airplane_attachment_strict": true,
	"four_two_single_allow_pair": true,
	"four_two_forbid_rocket_attachment": true,
	"four_two_single_forbid_joker_attachment": false,
	"straight_min": 5,
	"pair_chain_min": 3,
	"airplane_min": 2,
}


# ---------------------------------------------------------------------------
# 规则开关解析
# ---------------------------------------------------------------------------

## 把外部 rules 字典解析成完整、已校验、已钳位的配置。纯函数，不写任何静态状态。
static func resolved_rules(rules: Dictionary = {}) -> Dictionary:
	var src: Dictionary = rules if typeof(rules) == TYPE_DICTIONARY else {}
	return {
		"multiplier_cap": _int_rule(src, "multiplier_cap", 1024, 1, 1000000000),
		"spring_enabled": _bool_rule(src, "spring_enabled", true),
		"anti_spring_enabled": _bool_rule(src, "anti_spring_enabled", true),
		"airplane_attachment_strict": _bool_rule(src, "airplane_attachment_strict", true),
		"four_two_single_allow_pair": _bool_rule(src, "four_two_single_allow_pair", true),
		"four_two_forbid_rocket_attachment": _bool_rule(src, "four_two_forbid_rocket_attachment", true),
		"four_two_single_forbid_joker_attachment": _bool_rule(
			src, "four_two_single_forbid_joker_attachment", false
		),
		"straight_min": _int_rule(src, "straight_min", 5, 1, MAX_CHAIN_LEN),
		"pair_chain_min": _int_rule(src, "pair_chain_min", 3, 1, MAX_CHAIN_LEN),
		"airplane_min": _int_rule(src, "airplane_min", 2, 1, MAX_CHAIN_LEN),
	}


static func _bool_rule(src: Dictionary, key: String, fallback: bool) -> bool:
	var v: Variant = src.get(key, null)
	if typeof(v) == TYPE_BOOL:
		return bool(v)
	if typeof(v) == TYPE_INT:
		return int(v) != 0
	return fallback


static func _int_rule(src: Dictionary, key: String, fallback: int, lo: int, hi: int) -> int:
	var v: Variant = src.get(key, null)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return fallback
	var raw: int = _int_value(v, fallback)
	return clampi(raw, lo, hi)


## 严格取值：只接受整数或"值等于其整数"的有限浮点，其余回退，绝不截断 3.7。
static func _int_value(v: Variant, fallback: int) -> int:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return int(v)
	if t == TYPE_FLOAT:
		var f: float = v
		if is_finite(f) and f == floor(f):
			return int(f)
		return fallback
	return fallback


# ---------------------------------------------------------------------------
# classify —— 返回全部合法解释，固定排序，不返回非法解释
# ---------------------------------------------------------------------------

static func classify(cards: Array, rules: Dictionary = {}) -> Array:
	var out: Array = []
	var summary: Dictionary = Cards.deck_summary(cards, rules.get("double_deck",false))
	if not bool(summary["ok"]):
		return out
	var counts: Array = summary["counts"]
	var total: int = 0
	for r in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		total += int(counts[r])
	if total <= 0:
		return out
	var cfg: Dictionary = resolved_rules(rules)
	var seen: Dictionary = {}

	var filled: Array = []
	for r in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if int(counts[r]) > 0:
			filled.append(r)

	_classify_basic(counts, total, filled, out, seen)
	if rules.get("double_deck",false):
		if total == 2 and counts[16] == 1 and counts[17] == 1: out.clear()
		if total == 4 and counts[16] == 2 and counts[17] == 2:
			_add_interp(out,seen,total,"rocket",17,1)
		if filled.size()==1 and total>=5 and total<=8:
			_add_interp(out,seen,total,"bomb",int(filled[0]),1)
	_classify_chains(counts, total, filled, cfg, out, seen)
	_classify_airplanes(counts, total, cfg, out, seen)
	_classify_four(counts, total, cfg, out, seen)

	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _cmp_interpretation(a, b))
	return out


## 排序固定：PATTERNS 索引升序 → main_rank 升序 → chain_length 升序。
static func _cmp_interpretation(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = PATTERNS.find(String(a["pattern"]))
	var pb: int = PATTERNS.find(String(b["pattern"]))
	if pa != pb:
		return pa < pb
	var ma: int = int(a["main_rank"])
	var mb: int = int(b["main_rank"])
	if ma != mb:
		return ma < mb
	return int(a["chain_length"]) < int(b["chain_length"])


static func _add_interp(
	out: Array, seen: Dictionary, total: int, pattern: String, main_rank: int, chain_length: int
) -> void:
	var key: String = "%s|%d|%d|%d" % [pattern, main_rank, chain_length, total]
	if seen.has(key):
		return
	seen[key] = true
	out.append({
		"pattern": pattern,
		"main_rank": main_rank,
		"chain_length": chain_length,
		"card_count": total,
	})


static func _is_consecutive(ranks: Array) -> bool:
	if ranks.is_empty():
		return false
	return int(ranks[ranks.size() - 1]) - int(ranks[0]) + 1 == ranks.size()


static func _classify_basic(
	counts: Array, total: int, filled: Array, out: Array, seen: Dictionary
) -> void:
	if filled.size() == 1:
		var r: int = int(filled[0])
		var c: int = int(counts[r])
		if c == 1:
			_add_interp(out, seen, total, "single", r, 1)
		elif c == 2:
			_add_interp(out, seen, total, "pair", r, 1)
		elif c == 3:
			_add_interp(out, seen, total, "triple", r, 1)
		elif c == 4 and r <= Cards.ORDINARY_RANK_MAX:
			_add_interp(out, seen, total, "bomb", r, 1)
		return

	# 王炸：小王 + 大王，各 1 张，main_rank 固定 17（RULES §5）
	if (
		total == 2
		and int(counts[Cards.JOKER_SMALL_RANK]) == 1
		and int(counts[Cards.JOKER_BIG_RANK]) == 1
	):
		_add_interp(out, seen, total, "rocket", Cards.JOKER_BIG_RANK, 1)

	if filled.size() == 2 and total == 4:
		for r in filled:
			if int(counts[r]) == 3:
				_add_interp(out, seen, total, "triple_single", int(r), 1)
				break

	if filled.size() == 2 and total == 5:
		var r3: int = -1
		var r2: int = -1
		for r in filled:
			var c: int = int(counts[r])
			if c == 3:
				r3 = int(r)
			elif c == 2:
				r2 = int(r)
		if r3 >= 0 and r2 >= 0:
			_add_interp(out, seen, total, "triple_pair", r3, 1)


static func _classify_chains(
	counts: Array, total: int, filled: Array, cfg: Dictionary, out: Array, seen: Dictionary
) -> void:
	var all_one: bool = true
	var all_two: bool = true
	var all_three: bool = true
	for r in filled:
		var c: int = int(counts[r])
		if c != 1:
			all_one = false
		if c != 2:
			all_two = false
		if c != 3:
			all_three = false
	if not _is_consecutive(filled):
		return
	var top: int = int(filled[filled.size() - 1])
	var span: int = filled.size()
	if top > CHAIN_RANK_MAX:
		return
	if all_one and total == span and span >= int(cfg["straight_min"]):
		_add_interp(out, seen, total, "straight", top, span)
	if all_two and total == span * 2 and span >= int(cfg["pair_chain_min"]):
		_add_interp(out, seen, total, "pair_chain", top, span)
	if all_three and total == span * 3 and span >= int(cfg["airplane_min"]):
		_add_interp(out, seen, total, "triple_chain", top, span)


static func _classify_airplanes(
	counts: Array, total: int, cfg: Dictionary, out: Array, seen: Dictionary
) -> void:
	var strict: bool = bool(cfg["airplane_attachment_strict"])
	var n_min: int = int(cfg["airplane_min"])
	if total % 4 == 0:
		var n1: int = total >> 2
		if n1 >= n_min:
			_scan_airplane(counts, total, n1, 1, strict, "airplane_single", out, seen)
	if total % 5 == 0:
		var n2: int = int(total / 5)
		if n2 >= n_min:
			_scan_airplane(counts, total, n2, 2, strict, "airplane_pair", out, seen)


## 扫过所有可能的主体窗口（起点 start，长度 n），判定附件口径。
static func _scan_airplane(
	counts: Array,
	total: int,
	n: int,
	attach_size: int,
	strict: bool,
	pattern: String,
	out: Array,
	seen: Dictionary
) -> void:
	if n > MAX_CHAIN_LEN:
		return
	for start in range(CHAIN_RANK_MIN, CHAIN_RANK_MAX - n + 2):
		var main_ranks: Array = []
		var ok: bool = true
		for i in range(n):
			var r: int = start + i
			var c: int = int(counts[r])
			if c < 3:
				ok = false
				break
			main_ranks.append(r)
		if not ok:
			continue
		var resid_total: int = total - 3 * n
		if resid_total != n * attach_size:
			continue
		var res_ranks: Array = []
		var res_ok: bool = true
		for r in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
			var resid: int = int(counts[r])
			if main_ranks.has(r):
				resid -= 3
			if resid <= 0:
				continue
			res_ranks.append(r)
			if strict:
				if main_ranks.has(r) or resid != attach_size:
					res_ok = false
					break
			else:
				if attach_size == 2 and resid % 2 != 0:
					res_ok = false
					break
		if not res_ok:
			continue
		if strict and res_ranks.size() != n:
			continue
		_add_interp(out, seen, total, pattern, int(main_ranks[main_ranks.size() - 1]), n)


static func _classify_four(
	counts: Array, total: int, cfg: Dictionary, out: Array, seen: Dictionary
) -> void:
	var ranks4: Array = []
	for r in range(Cards.RANK_MIN, Cards.ORDINARY_RANK_MAX + 1):
		if int(counts[r]) == 4:
			ranks4.append(r)
	if ranks4.size() != 1:
		return
	var main_rank: int = int(ranks4[0])

	if total == 6:
		var rest: Array = []
		for r in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
			if r == main_rank:
				continue
			var c: int = int(counts[r])
			if c > 0:
				rest.append([r, c])
		var valid: bool = false
		if rest.size() == 1:
			valid = bool(cfg["four_two_single_allow_pair"])
		elif rest.size() == 2:
			if int(rest[0][1]) == 1 and int(rest[1][1]) == 1:
				valid = true
				if bool(cfg["four_two_forbid_rocket_attachment"]):
					var a: int = int(rest[0][0])
					var b: int = int(rest[1][0])
					if a == Cards.JOKER_SMALL_RANK and b == Cards.JOKER_BIG_RANK:
						valid = false
				if bool(cfg["four_two_single_forbid_joker_attachment"]):
					if (
						Cards.is_joker_rank(int(rest[0][0]))
						or Cards.is_joker_rank(int(rest[1][0]))
					):
						valid = false
		if valid:
			_add_interp(out, seen, total, "four_two_single", main_rank, 1)

	if total == 8:
		var pair_ranks: Array = []
		var bad: bool = false
		for r in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
			if r == main_rank:
				continue
			var c: int = int(counts[r])
			if c == 0:
				continue
			if c != 2:
				bad = true
				break
			pair_ranks.append(r)
		if not bad and pair_ranks.size() == 2:
			_add_interp(out, seen, total, "four_two_pair", main_rank, 1)


# ---------------------------------------------------------------------------
# beats —— 同型同长比主体点值；炸弹压普通；四炸比点；王炸最大；相同不算压
# ---------------------------------------------------------------------------

static func beats(candidate: Dictionary, target: Dictionary, rules: Dictionary = {}) -> bool:
	var cand: Dictionary = _move_shape(candidate, rules)
	if cand.is_empty():
		return false
	if typeof(target) != TYPE_DICTIONARY or target.is_empty():
		return true
	if String(target.get("type", "")) == "pass":
		return true
	var tgt: Dictionary = _move_shape(target, rules)
	if tgt.is_empty():
		return false

	var cp: String = String(cand["pattern"])
	var tp: String = String(tgt["pattern"])
	if cp == "rocket":
		return tp != "rocket"
	if tp == "rocket":
		return false
	if cp == "bomb":
		if tp == "bomb":
			if cand.card_count != tgt.card_count: return int(cand.card_count) > int(tgt.card_count)
			return int(cand["main_rank"]) > int(tgt["main_rank"])
		return true
	if tp == "bomb":
		return false
	if cp != tp:
		return false
	if int(cand["card_count"]) != int(tgt["card_count"]):
		return false
	if int(cand["chain_length"]) != int(tgt["chain_length"]):
		return false
	return int(cand["main_rank"]) > int(tgt["main_rank"])


## Move 结构自检（不做牌型重算：调用方必须先 normalize，Q5）。
static func _move_shape(move: Dictionary, rules: Dictionary) -> Dictionary:
	if typeof(move) != TYPE_DICTIONARY:
		return {}
	if String(move.get("type", "")) != "play":
		return {}
	var pattern: String = String(move.get("pattern", ""))
	if PATTERNS.find(pattern) < 0:
		return {}
	if not move.has("main_rank"):
		return {}
	var mr: int = _int_value(move["main_rank"], -1)
	if mr < Cards.RANK_MIN or mr > Cards.RANK_MAX:
		return {}
	var chain: int = 1
	if move.has("chain_length"):
		chain = _int_value(move["chain_length"], 1)
		if chain < 1 or chain > MAX_CHAIN_LEN:
			return {}
	var cards_v: Variant = move.get("cards", null)
	if typeof(cards_v) != TYPE_ARRAY:
		return {}
	var arr: Array = cards_v
	if arr.is_empty():
		return {}
	# Validate the actual cards, including attachments, before accepting a declared shape.
	var actual := normalize(arr, pattern, mr, rules)
	if actual.is_empty() or int(actual.chain_length) != chain:
		return {}
	return {
		"pattern": pattern,
		"main_rank": mr,
		"chain_length": chain,
		"card_count": arr.size(),
	}


# ---------------------------------------------------------------------------
# normalize —— 服务端重新计算验证，忽略调用方填的强度字段
# ---------------------------------------------------------------------------

static func normalize(
	cards: Array, pattern: String, main_rank: int, rules: Dictionary = {}
) -> Dictionary:
	if PATTERNS.find(pattern) < 0:
		return {}
	var interps: Array = classify(cards, rules)
	if interps.is_empty():
		return {}
	for it in interps:
		if String(it["pattern"]) != pattern:
			continue
		if int(it["main_rank"]) != main_rank:
			continue
		return {
			"type": "play",
			"cards": Cards.sort_cards(cards),
			"pattern": pattern,
			"main_rank": int(it["main_rank"]),
			"chain_length": int(it["chain_length"]),
			"card_count": int(it["card_count"]),
		}
	return {}


# ---------------------------------------------------------------------------
# legal_moves —— 点数桶枚举，不遍历 2^20 子集
# ---------------------------------------------------------------------------

static func legal_moves(hand: Array, target: Dictionary, rules: Dictionary = {}) -> Array:
	return legal_moves_timed(hand, target, rules)["moves"]


## 附带耗时的版本（不改签名、无静态状态）。枚举内部按"点数桶 + 每桶物理组合"构造。
static func legal_moves_timed(
	hand: Array, target: Dictionary, rules: Dictionary = {}
) -> Dictionary:
	var begin: int = Time.get_ticks_usec()
	var moves: Array = _enumerate(hand, target, rules)
	var elapsed: float = float(Time.get_ticks_usec() - begin) / 1000.0
	return {
		"ok": true,
		"moves": moves,
		"count": moves.size(),
		"elapsed_ms": elapsed,
	}


# Packet games use one physical representative per rank shape for hints and AI.
# A manual play may use any matching IDs; normalize() validates it independently.
static func _packet_choices(hand: Array, target: Dictionary, cfg: Dictionary) -> Array:
	var groups := {}
	for id in Cards.sort_cards(hand):
		var r := Cards.rank_of(id)
		if not groups.has(r): groups[r] = []
		groups[r].append(id)
	var output := []
	var responding: bool = target.get("type","") == "play"
	if responding and _move_shape(target,cfg).is_empty(): return []
	var wanted := str(target.get("pattern","")) if responding else ""
	if wanted == "rocket": return [{"type":"pass","cards":[]}]
	var offer := func(ids: Array, kind: String, high: int, span: int):
		if responding:
			if kind == "bomb":
				if wanted == "bomb":
					var width: int = target.cards.size()
					if ids.size()<width or (ids.size()==width and high<=int(target.main_rank)): return
			elif kind != "rocket":
				if wanted != kind or high<=int(target.main_rank) or ids.size()!=target.cards.size(): return
		var sorted := ids.duplicate()
		sorted.sort()
		output.append({"type":"play","cards":sorted,"pattern":kind,"main_rank":high,"chain_length":span,"card_count":ids.size()})
	var ranks := groups.keys()
	ranks.sort()
	var weak := ranks.duplicate()
	weak.sort_custom(func(a,b): return groups[a].size()<groups[b].size() or (groups[a].size()==groups[b].size() and a<b))
	for r in ranks:
		var pile: Array = groups[r]
		for width in range(1,mini(8,pile.size())+1):
			var kind: String = ["","single","pair","triple"][width] if width<=3 else "bomb"
			offer.call(pile.slice(0,width),kind,r,1)
		if pile.size()>=3:
			for k in ranks:
				if k==r: continue
				offer.call(pile.slice(0,3)+[groups[k][0]],"triple_single",r,1)
				if groups[k].size()>=2: offer.call(pile.slice(0,3)+groups[k].slice(0,2),"triple_pair",r,1)
		if pile.size()>=4:
			if cfg.four_two_single_allow_pair and (not responding or wanted=="four_two_single"):
				for k in weak:
					if k==r or groups[k].size()<2: continue
					offer.call(pile.slice(0,4)+groups[k].slice(0,2),"four_two_single",r,1)
					break
			for w in [1,2]:
				var kind := "four_two_single" if w==1 else "four_two_pair"
				if responding and wanted!=kind: continue
				var ids := pile.slice(0,4)
				for k in weak:
					if k==r or groups[k].size()<w: continue
					ids.append_array(groups[k].slice(0,w))
					if ids.size()==4+2*w: break
				if not normalize(ids,kind,r,cfg).is_empty(): offer.call(ids,kind,r,1)
		for w in [1,2,3]:
			var run := []
			for end in range(r,15):
				if not groups.has(end) or groups[end].size()<w: break
				run.append_array(groups[end].slice(0,w))
				var span: int = end-r+1
				if span < [0,cfg.straight_min,cfg.pair_chain_min,cfg.airplane_min][w]: continue
				offer.call(run,["","straight","pair_chain","triple_chain"][w],end,span)
				if w != 3: continue
				for wing in [1,2]:
					var kind := "airplane_single" if wing==1 else "airplane_pair"
					if responding and wanted!=kind: continue
					var ids := run.duplicate()
					for k in weak:
						if (k>=r and k<=end) or groups[k].size()<wing: continue
						ids.append_array(groups[k].slice(0,wing))
						if ids.size()==span*(3+wing): break
					if ids.size()==span*(3+wing) and not normalize(ids,kind,end,cfg).is_empty():
						offer.call(ids,kind,end,span)
	var joker_count := 2 if cfg.double_deck else 1
	if groups.get(16,[]).size()==joker_count and groups.get(17,[]).size()==joker_count:
		offer.call(groups[16]+groups[17],"rocket",17,1)
	if responding: output.append({"type":"pass","cards":[]})
	return output

static func _enumerate(hand: Array, target: Dictionary, rules: Dictionary = {}) -> Array:
	var plays: Array = []
	var summary: Dictionary = Cards.deck_summary(hand, rules.get("double_deck",false))
	if not bool(summary["ok"]):
		return plays
	var cfg: Dictionary = resolved_rules(rules)
	if rules.get("double_deck",false) or rules.get("packet_moves",false):
		cfg.double_deck = rules.get("double_deck",false)
		return _packet_choices(hand,target,cfg)

	# 点数桶：rank -> 升序 card_id 数组
	var buckets: Dictionary = {}
	for raw in hand:
		var id: int = Cards.to_card_id(raw)
		var r: int = Cards.rank_of(id)
		if not buckets.has(r):
			buckets[r] = []
		var b: Array = buckets[r]
		b.append(id)
	for r in buckets.keys():
		var sorted_b: Array = buckets[r]
		sorted_b.sort()
	var ranks: Array = buckets.keys()
	ranks.sort()

	# target 解析
	var has_target: bool = false
	var tpat: String = ""
	var tmain: int = -1
	var tlen: int = 1
	if typeof(target) == TYPE_DICTIONARY and not target.is_empty():
		var ttype: String = String(target.get("type", ""))
		if ttype == "play":
			var tshape: Dictionary = _move_shape(target, cfg)
			if tshape.is_empty():
				return plays
			tpat = String(tshape["pattern"])
			tmain = int(tshape["main_rank"])
			tlen = int(tshape["chain_length"])
			has_target = true
			if tpat == "rocket":
				# 王炸压一切：无实体动作可压，只允许不出
				plays.append({"type": "pass", "cards": []})
				return plays
		elif ttype != "pass":
			return plays

	# 先按牌型、主点和长度分组，组内按实体牌集合去重。
	var acc: Dictionary = {}
	var gen_all: bool = not has_target

	# 单/对/三：只在领出或同型时生成
	if gen_all or tpat == "single":
		_gen_n_of_kind(buckets, ranks, 1, "single", acc)
	if gen_all or tpat == "pair":
		_gen_n_of_kind(buckets, ranks, 2, "pair", acc)
	if gen_all or tpat == "triple":
		_gen_n_of_kind(buckets, ranks, 3, "triple", acc)
	if gen_all or tpat == "triple_single":
		_gen_triple_attach(buckets, ranks, 1, "triple_single", acc)
	if gen_all or tpat == "triple_pair":
		_gen_triple_attach(buckets, ranks, 2, "triple_pair", acc)
	if gen_all or tpat == "straight":
		_gen_chain(buckets, ranks, int(cfg["straight_min"]), 1, "straight", has_target, tlen, acc)
	if gen_all or tpat == "pair_chain":
		_gen_chain(buckets, ranks, int(cfg["pair_chain_min"]), 2, "pair_chain", has_target, tlen, acc)
	if gen_all or tpat == "triple_chain":
		_gen_chain(buckets, ranks, int(cfg["airplane_min"]), 3, "triple_chain", has_target, tlen, acc)
	if gen_all or tpat == "airplane_single":
		_gen_airplane(
			buckets, ranks, int(cfg["airplane_min"]), 1,
			bool(cfg["airplane_attachment_strict"]), "airplane_single",
			has_target, tlen, acc
		)
	if gen_all or tpat == "airplane_pair":
		_gen_airplane(
			buckets, ranks, int(cfg["airplane_min"]), 2,
			bool(cfg["airplane_attachment_strict"]), "airplane_pair",
			has_target, tlen, acc
		)
	if gen_all or tpat == "four_two_single":
		_gen_four_two(buckets, ranks, cfg, 1, "four_two_single", acc)
	if gen_all or tpat == "four_two_pair":
		_gen_four_two(buckets, ranks, cfg, 2, "four_two_pair", acc)

	# 炸弹与王炸永远生成（炸弹压普通、同型比点、王炸最大）
	_gen_bombs(buckets, ranks, acc)
	_gen_rocket(buckets, acc)

	# 同组牌数相等，倒序位掩码取负后升序排列等价于按牌号字典序。
	var keys: Array = acc.keys()
	keys.sort()
	for key in keys:
		var entry: Array = acc[key]
		var pattern: String = String(entry[0])
		var main_rank: int = int(entry[1])
		# 兜底过滤：生成侧已按 target 收窄，这里再做一次口径校验
		if not _can_beat(has_target, tpat, tmain, pattern, main_rank):
			continue
		var group: Dictionary = entry[3]
		var masks := group.keys()
		masks.sort()
		for code in masks:
			var cs: Array = group[code]
			plays.append({
				"type": "play",
				"cards": cs,
				"pattern": pattern,
				"main_rank": main_rank,
				"chain_length": int(entry[2]),
				"card_count": cs.size(),
			})
	if has_target:
		plays.append({"type": "pass", "cards": []})
	return plays


static func _can_beat(
	has_target: bool, tpat: String, tmain: int, pattern: String, main_rank: int
) -> bool:
	if not has_target:
		return true
	if pattern == "rocket":
		return true
	if pattern == "bomb":
		if tpat == "bomb":
			return main_rank > tmain
		return true
	if tpat == "bomb" or tpat == "rocket":
		return false
	if pattern != tpat:
		return false
	return main_rank > tmain


static func _ctx(pattern: String, main_rank: int, chain: int) -> Dictionary:
	return {"pattern": pattern, "main_rank": main_rank, "chain": chain}


## 点数小于 32，最长顺子 12，实体牌编号 0 至 53。
static func _push(
	acc: Dictionary, pattern: String, main_rank: int, chain: int, cards: Array
) -> void:
	var key := (PATTERNS.find(pattern) * 32 + main_rank) * 16 + chain
	if not acc.has(key):
		acc[key] = [pattern, main_rank, chain, {}]
	var group: Dictionary = acc[key][3]
	var mask := 0
	for id in cards:
		mask |= 1 << (53 - int(id))
	if group.has(-mask):
		return
	var c := cards.duplicate()
	c.sort()
	group[-mask] = c

## 全部 k 元物理组合（顺序无关）。
static func _combos_k(arr: Array, k: int) -> Array:
	var out: Array = []
	var n: int = arr.size()
	if k <= 0 or k > n:
		return out
	var idx: Array = []
	idx.resize(k)
	for i in range(k):
		idx[i] = i
	while true:
		var combo: Array = []
		for i in range(k):
			combo.append(arr[idx[i]])
		out.append(combo)
		var pos: int = k - 1
		while pos >= 0 and int(idx[pos]) == n - k + pos:
			pos -= 1
		if pos < 0:
			break
		idx[pos] = int(idx[pos]) + 1
		for i in range(pos + 1, k):
			idx[i] = int(idx[i - 1]) + 1
	return out


## parts[i] 是一组可选项（每项是若干 card_id）；取"每个 part 恰好选一项"的笛卡尔积。
static func _rec_product(parts: Array, idx: int, cur: Array, ctx: Dictionary, acc: Dictionary) -> void:
	if idx >= parts.size():
		_push(acc, String(ctx["pattern"]), int(ctx["main_rank"]), int(ctx["chain"]), cur)
		return
	var opts: Array = parts[idx]
	for opt in opts:
		var added: int = 0
		for c in opt:
			cur.append(c)
			added += 1
		_rec_product(parts, idx + 1, cur, ctx, acc)
		cur.resize(cur.size() - added)


static func _lengths(min_len: int, max_len: int, has_target: bool, tlen: int) -> Array:
	var out: Array = []
	var lo: int = maxi(1, min_len)
	if has_target:
		if tlen >= lo and tlen <= max_len:
			out.append(tlen)
		return out
	for L in range(lo, max_len + 1):
		out.append(L)
	return out


static func _gen_n_of_kind(
	buckets: Dictionary, ranks: Array, k: int, pattern: String, acc: Dictionary
) -> void:
	for r in ranks:
		var b: Array = buckets[r]
		if b.size() < k:
			continue
		for combo in _combos_k(b, k):
			_push(acc, pattern, int(r), 1, combo)


static func _gen_bombs(buckets: Dictionary, ranks: Array, acc: Dictionary) -> void:
	for r in ranks:
		if int(r) > Cards.ORDINARY_RANK_MAX:
			continue
		var b: Array = buckets[r]
		if b.size() == 4:
			_push(acc, "bomb", int(r), 1, b)


static func _gen_rocket(buckets: Dictionary, acc: Dictionary) -> void:
	if buckets.has(Cards.JOKER_SMALL_RANK) and buckets.has(Cards.JOKER_BIG_RANK):
		_push(acc, "rocket", Cards.JOKER_BIG_RANK, 1, [Cards.JOKER_SMALL_ID, Cards.JOKER_BIG_ID])


## 三带一（attach_size=1）/ 三带对（attach_size=2）。附件不与主体同点。
static func _gen_triple_attach(
	buckets: Dictionary, ranks: Array, attach_size: int, pattern: String, acc: Dictionary
) -> void:
	for r in ranks:
		var b: Array = buckets[r]
		if b.size() < 3:
			continue
		var main_combos: Array = _combos_k(b, 3)
		var attach_opts: Array = []
		for r2 in ranks:
			if int(r2) == int(r):
				continue
			var b2: Array = buckets[r2]
			if attach_size == 1:
				for c in b2:
					attach_opts.append([c])
			else:
				if b2.size() < 2:
					continue
				for pc in _combos_k(b2, 2):
					attach_opts.append(pc)
		if attach_opts.is_empty():
			continue
		_rec_product([main_combos, attach_opts], 0, [], _ctx(pattern, int(r), 1), acc)


## 顺子（per_rank=1，chain=张数）/ 连对（2，链长=对数）/ 纯飞机（3，链长=三张组数）
static func _gen_chain(
	buckets: Dictionary,
	ranks: Array,
	min_len: int,
	per_rank: int,
	pattern: String,
	has_target: bool,
	tlen: int,
	acc: Dictionary
) -> void:
	for L in _lengths(min_len, MAX_CHAIN_LEN, has_target, tlen):
		for start in range(CHAIN_RANK_MIN, CHAIN_RANK_MAX - L + 2):
			var parts: Array = []
			var ok: bool = true
			for i in range(L):
				var r: int = start + i
				if not buckets.has(r):
					ok = false
					break
				var b: Array = buckets[r]
				if b.size() < per_rank:
					ok = false
					break
				parts.append(_combos_k(b, per_rank))
			if not ok or parts.size() != L:
				continue
			_rec_product(parts, 0, [], _ctx(pattern, start + L - 1, L), acc)


## 飞机带单（attach_size=1）/ 飞机带对（2）。chain_length = 三张组数 n。
static func _gen_airplane(
	buckets: Dictionary,
	ranks: Array,
	min_n: int,
	attach_size: int,
	strict: bool,
	pattern: String,
	has_target: bool,
	tlen: int,
	acc: Dictionary
) -> void:
	for n in _lengths(min_n, MAX_CHAIN_LEN, has_target, tlen):
		for start in range(CHAIN_RANK_MIN, CHAIN_RANK_MAX - n + 2):
			var main_parts: Array = []
			var ok: bool = true
			for i in range(n):
				var r: int = start + i
				if not buckets.has(r):
					ok = false
					break
				var b: Array = buckets[r]
				if b.size() < 3:
					ok = false
					break
				main_parts.append(_combos_k(b, 3))
			if not ok:
				continue
			var main_rank: int = start + n - 1
			if strict:
				var pool_ranks: Array = []
				for r in ranks:
					if int(r) >= start and int(r) <= main_rank:
						continue
					var b2: Array = buckets[r]
					if attach_size == 1:
						if b2.size() >= 1:
							pool_ranks.append(int(r))
					else:
						if b2.size() >= 2:
							pool_ranks.append(int(r))
				for subset in _combos_k(pool_ranks, n):
					var parts: Array = main_parts.duplicate()
					for r3 in subset:
						var b3: Array = buckets[r3]
						if attach_size == 1:
							var one_opts: Array = []
							for c in b3:
								one_opts.append([c])
							parts.append(one_opts)
						else:
							parts.append(_combos_k(b3, 2))
					_rec_product(parts, 0, [], _ctx(pattern, main_rank, n), acc)
			else:
				# 宽松口径：附件可取自主体残余牌、可重复点数
				for main_set in _product_list(main_parts):
					var used: Dictionary = {}
					for c in main_set:
						used[c] = true
					var remaining: Array = []
					for r in ranks:
						var b4: Array = buckets[r]
						for c in b4:
							if not used.has(c):
								remaining.append(c)
					remaining.sort()
					var attach_sets: Array = []
					if attach_size == 1:
						attach_sets = _combos_k(remaining, n)
					else:
						attach_sets = _pair_combos(remaining, n)
					for aset in attach_sets:
						var merged: Array = main_set.duplicate()
						for c in aset:
							merged.append(c)
						_push(acc, pattern, main_rank, n, merged)


## parts 的全部笛卡尔组合（不推到 acc，供宽松口径二次处理）。
static func _product_list(parts: Array) -> Array:
	var out: Array = []
	var cur: Array = []
	_product_list_rec(parts, 0, cur, out)
	return out


static func _product_list_rec(parts: Array, idx: int, cur: Array, out: Array) -> void:
	if idx >= parts.size():
		out.append(cur.duplicate())
		return
	for opt in parts[idx]:
		var added: int = 0
		for c in opt:
			cur.append(c)
			added += 1
		_product_list_rec(parts, idx + 1, cur, out)
		cur.resize(cur.size() - added)


## 从 pool 中取 n 对（每对同点，点数可重复），返回物理集合列表。
static func _pair_combos(pool: Array, need: int) -> Array:
	var by_rank: Dictionary = {}
	var order: Array = []
	for c in pool:
		var r: int = Cards.rank_of(int(c))
		if not by_rank.has(r):
			by_rank[r] = []
			order.append(r)
		var b: Array = by_rank[r]
		b.append(int(c))
	for r in order:
		var b2: Array = by_rank[r]
		b2.sort()
	var out: Array = []
	_pair_rec(order, 0, by_rank, need, [], out)
	return out


static func _pair_rec(
	order: Array, idx: int, by_rank: Dictionary, need: int, cur: Array, out: Array
) -> void:
	if need == 0:
		out.append(cur.duplicate())
		return
	if idx >= order.size():
		return
	var r: int = int(order[idx])
	var b: Array = by_rank[r]
	var max_k: int = mini(b.size() >> 1, need)
	for k in range(0, max_k + 1):
		if k == 0:
			_pair_rec(order, idx + 1, by_rank, need, cur, out)
		else:
			for combo in _combos_k(b, k * 2):
				var added: Array = cur.duplicate()
				for c in combo:
					added.append(c)
				_pair_rec(order, idx + 1, by_rank, need - k, added, out)


## 四带二单（attach_kind=1）/ 四带二对（2）。
static func _gen_four_two(
	buckets: Dictionary,
	ranks: Array,
	cfg: Dictionary,
	attach_kind: int,
	pattern: String,
	acc: Dictionary
) -> void:
	for r in ranks:
		if int(r) > Cards.ORDINARY_RANK_MAX:
			continue
		var b: Array = buckets[r]
		if b.size() != 4:
			continue
		var main_combo: Array = b.duplicate()
		if attach_kind == 1:
			var pool: Array = []
			for r2 in ranks:
				if int(r2) == int(r):
					continue
				var b2: Array = buckets[r2]
				for c in b2:
					pool.append(c)
			pool.sort()
			for combo in _combos_k(pool, 2):
				var ra: int = Cards.rank_of(int(combo[0]))
				var rb: int = Cards.rank_of(int(combo[1]))
				if not bool(cfg["four_two_single_allow_pair"]) and ra == rb:
					continue
				if (
					bool(cfg["four_two_forbid_rocket_attachment"])
					and ra == Cards.JOKER_SMALL_RANK
					and rb == Cards.JOKER_BIG_RANK
				):
					continue
				if bool(cfg["four_two_single_forbid_joker_attachment"]):
					if Cards.is_joker_rank(ra) or Cards.is_joker_rank(rb):
						continue
				var merged: Array = main_combo.duplicate()
				for c in combo:
					merged.append(c)
				_push(acc, pattern, int(r), 1, merged)
		else:
			var pair_ranks: Array = []
			for r2 in ranks:
				if int(r2) == int(r):
					continue
				if (buckets[r2] as Array).size() >= 2:
					pair_ranks.append(int(r2))
			for i in range(pair_ranks.size()):
				for j in range(i + 1, pair_ranks.size()):
					var opts_a: Array = _combos_k(buckets[pair_ranks[i]], 2)
					var opts_b: Array = _combos_k(buckets[pair_ranks[j]], 2)
					_rec_product([[main_combo], opts_a, opts_b], 0, [], _ctx(pattern, int(r), 1), acc)
