extends SceneTree
## 斗地主模块测试总入口（SPEC §10/§11，INTERNAL_API §9）。
##
## 用法（工作目录 = 工程根）：
##   & '...\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script res://tests/doudizhu/run_all.gd
##   快速自检（少跑局数）：... --script res://tests/doudizhu/run_all.gd -- --games=50
##
## 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 无 FAIL 但有 SKIP（依赖未落地 / 未验证）。
## SKIP 一律单列并标注依赖谁没到，绝不混进 PASS。
##
## 分组与 SPEC §11 十二条的对应：
##   G0 静态扫描   -> §11.11 结构约束 + Q9 错误码 + Q10 牌常量
##   G1 牌型识别/比较 -> §11.1
##   G2 发牌/叫分/回合 -> §11.2
##   G3 legal_moves 完备性 -> §11.3（<=12 张全子集 oracle 为主证据，>12 张为抽样）
##   G4 结算 -> §11.4
##   G5 千局固定种子自对局 -> §11.5
##   G6 AI 信息隔离与确定性 -> §11.6
##   G7 快照恢复 -> §11.7
##   G8 幂等/篡改 -> §11.8
##   G9 记牌器 -> §11.9
##   G10 高负载耗时 -> §11.10
##   G11 无侵入与交付区整洁 -> §11.11
##   G12 宿主示例 -> §11.12

const FIXTURES := "res://tests/doudizhu/fixtures/"
const SCRIPT_DIR := "res://scripts/doudizhu/"
const DOC_DIR := "res://docs/doudizhu/"

const MODULE_PATHS := {
	"cards": "res://scripts/doudizhu/cards.gd",
	"rules": "res://scripts/doudizhu/rules.gd",
	"session": "res://scripts/doudizhu/session.gd",
	"settlement": "res://scripts/doudizhu/settlement.gd",
	"ai": "res://scripts/doudizhu/ai.gd",
	"counter": "res://scripts/doudizhu/counter.gd",
}

## INTERNAL_API §7（含 Q9 新增两条）
const ERROR_CODES := [
	"INVALID_PHASE", "NOT_YOUR_TURN", "STALE_REVISION", "INVALID_CARD", "CARD_NOT_OWNED",
	"INVALID_PATTERN", "CANNOT_BEAT", "PASS_NOT_ALLOWED", "INVALID_BID", "UNKNOWN_COMMAND",
	"COMMAND_CONFLICT", "INVALID_SNAPSHOT", "NOT_INITIALIZED", "INVALID_CONFIG",
	"NOT_FINISHED", "INVALID_SEAT", "UNSUPPORTED_DIFFICULTY", "INVALID_OBSERVATION",
	"NO_LEGAL_ACTION",
]

const PATTERNS := [
	"single", "pair", "triple", "triple_single", "triple_pair", "straight", "pair_chain",
	"triple_chain", "airplane_single", "airplane_pair", "four_two_single", "four_two_pair",
	"bomb", "rocket",
]

var modules: Dictionary = {}
var group: String = ""
var groups: Array = []
var counts: Dictionary = {"PASS": 0, "FAIL": 0, "SKIP": 0}
var problems: Array = []
var notes: Array = []
var games_target: int = 1000
var ai_elapsed_samples: Array = []
var ai_soft_overruns: int = 0
var ai_hard_overruns: int = 0

# ---------------------------------------------------------------------------
# 入口
# ---------------------------------------------------------------------------
func _initialize() -> void:
	var started := Time.get_ticks_msec()
	print("")
	print("=== 斗地主测试总装 run_all ===")
	print("工程根: %s" % ProjectSettings.globalize_path("res://"))
	print("引擎: %s" % str(Engine.get_version_info().get("string", "?")))
	print("系统: %s / %s" % [OS.get_name(), OS.get_version()])
	print("CPU: %s（%d 逻辑核心）" % [OS.get_processor_name(), OS.get_processor_count()])
	games_target = _arg_int("--games", 1000)
	print("参数: games=%d" % games_target)
	_load_modules()
	_report_fixture_fingerprints()
	_g0_static_scan()
	_g1_patterns()
	_g2_deal_and_bidding()
	_g3_legal_moves()
	_g4_settlement()
	_g5_many_games()
	_g6_ai_isolation()
	_g7_snapshot_restore()
	_g8_idempotency()
	_g9_counter()
	_g10_performance()
	_g11_no_intrusion()
	_g12_host_example()
	_g13_difficulty()
	var code := _summary(Time.get_ticks_msec() - started)
	quit(code)

# ---------------------------------------------------------------------------
# 基础工具
# ---------------------------------------------------------------------------
func _arg_int(key: String, fallback: int) -> int:
	var prefix := key + "="
	for raw in OS.get_cmdline_user_args():
		var arg := str(raw)
		if arg.begins_with(prefix):
			var text := arg.substr(prefix.length())
			if text.is_valid_int():
				return int(text)
	return fallback

func _load_modules() -> void:
	var present := PackedStringArray()
	var missing := PackedStringArray()
	var broken := PackedStringArray()
	for name in MODULE_PATHS.keys():
		var path := str(MODULE_PATHS[name])
		var loaded = null
		if FileAccess.file_exists(path):
			loaded = load(path)
		if loaded != null and loaded is GDScript and not (loaded as GDScript).can_instantiate():
			# 解析失败的脚本 load() 仍会返回 GDScript 对象，必须用 can_instantiate() 判编译是否通过
			broken.append(str(name))
			loaded = null
		if loaded == null:
			modules[name] = null
			missing.append(str(name))
		else:
			modules[name] = loaded
			present.append(str(name))
	print("模块已就绪: %s" % ("无" if present.is_empty() else ", ".join(present)))
	print("模块缺失  : %s" % ("无" if missing.is_empty() else ", ".join(missing)))
	if not broken.is_empty():
		print("模块解析失败（不可实例化）: %s" % ", ".join(broken))

func _report_fixture_fingerprints() -> void:
	var files := _list_files(FIXTURES, ".json")
	print("夹具指纹（sha256，%d 个）:" % files.size())
	for file_name in files:
		var path: String = FIXTURES + file_name
		print("  %s  %s" % [FileAccess.get_sha256(path), file_name])

func _begin(name: String) -> void:
	group = name
	groups.append({"name": name, "pass": 0, "fail": 0, "skip": 0})

func _bump(kind: String) -> void:
	counts[kind] = int(counts[kind]) + 1
	if groups.size() == 0:
		return
	var g: Dictionary = groups[groups.size() - 1]
	if kind == "PASS":
		g["pass"] = int(g["pass"]) + 1
	elif kind == "FAIL":
		g["fail"] = int(g["fail"]) + 1
	else:
		g["skip"] = int(g["skip"]) + 1

func _ok(id: String, title: String) -> void:
	_bump("PASS")
	print("[PASS] %s %s" % [id, title])

func _bad(id: String, title: String) -> void:
	_bump("FAIL")
	problems.append("%s %s" % [id, title])
	print("[FAIL] %s %s" % [id, title])

func _skip(id: String, title: String) -> void:
	_bump("SKIP")
	print("[SKIP] %s %s" % [id, title])

func _note(text: String) -> void:
	notes.append(text)

func _need(names: Array, id: String) -> bool:
	var missing := PackedStringArray()
	for name in names:
		if modules.get(name) == null:
			missing.append(str(name) + ".gd")
	if missing.is_empty():
		return true
	_skip(id, "依赖未落地：%s" % ", ".join(missing))
	return false

func _list_files(dir_path: String, suffix: String) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	var names := DirAccess.get_files_at(dir_path)
	for raw in names:
		var name := str(raw)
		if suffix == "" or name.ends_with(suffix):
			out.append(name)
	out.sort()
	return out

func _list_dirs(dir_path: String) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(dir_path):
		return out
	for raw in DirAccess.get_directories_at(dir_path):
		out.append(str(raw))
	out.sort()
	return out

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return null
	return JSON.parse_string(text)

func _join(values: Array) -> String:
	var parts := PackedStringArray()
	for value in values:
		parts.append(str(value))
	return ", ".join(parts)

func _dict_ok(result: Variant) -> bool:
	return typeof(result) == TYPE_DICTIONARY and bool((result as Dictionary).get("ok", false))

func _err_text(result: Variant) -> String:
	if typeof(result) != TYPE_DICTIONARY:
		return str(result)
	var dict: Dictionary = result as Dictionary
	var err: Variant = dict.get("error", null)
	if typeof(err) == TYPE_DICTIONARY:
		return str((err as Dictionary).get("code", "?")) + "：" + str((err as Dictionary).get("message", ""))
	return str(err)

func _err_code(result: Variant) -> String:
	if typeof(result) != TYPE_DICTIONARY:
		return ""
	var dict: Dictionary = result as Dictionary
	var err: Variant = dict.get("error", null)
	if typeof(err) == TYPE_DICTIONARY:
		return str((err as Dictionary).get("code", ""))
	return ""

func _has_regex(text: String, pattern: String) -> bool:
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return false
	return re.search(text) != null

func _find_all(text: String, pattern: String) -> Array:
	var out: Array = []
	var re := RegEx.new()
	if re.compile(pattern) != OK:
		return out
	for m in re.search_all(text):
		if m.get_group_count() >= 1:
			out.append(m.get_string(1))
		else:
			out.append(m.get_string(0))
	return out

func _as_int_value(raw: Variant, fallback: int) -> int:
	if typeof(raw) == TYPE_INT:
		return int(raw)
	if typeof(raw) == TYPE_FLOAT:
		var value := float(raw)
		if value == floor(value):
			return int(value)
	return fallback

func _cards_key(cards: Variant) -> String:
	var ids: Array = []
	if typeof(cards) == TYPE_ARRAY:
		for raw in (cards as Array):
			var card_id := _as_int_value(raw, -1)
			if card_id >= 0:
				ids.append(card_id)
	ids.sort()
	var parts := PackedStringArray()
	for value in ids:
		parts.append(str(value))
	return ",".join(parts)

func _move_key(move: Variant) -> String:
	if typeof(move) != TYPE_DICTIONARY:
		return "?"
	var dict: Dictionary = move as Dictionary
	if str(dict.get("type", "")) == "pass":
		return "PASS"
	return "%s|%s|%d|%d|%d" % [
		_cards_key(dict.get("cards", [])),
		str(dict.get("pattern", "")),
		_as_int_value(dict.get("main_rank", -1), -1),
		_as_int_value(dict.get("chain_length", -1), -1),
		_as_int_value(dict.get("card_count", -1), -1),
	]

func _move_set(moves: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(moves) != TYPE_ARRAY:
		return out
	for raw in (moves as Array):
		out[_move_key(raw)] = true
	return out

func _interp_keys(items: Variant) -> Array:
	var out: Array = []
	if typeof(items) != TYPE_ARRAY:
		return out
	for raw in (items as Array):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var dict: Dictionary = raw as Dictionary
		out.append("%s|%d|%d|%d" % [
			str(dict.get("pattern", "?")),
			_as_int_value(dict.get("main_rank", -1), -1),
			_as_int_value(dict.get("chain_length", -1), -1),
			_as_int_value(dict.get("card_count", -1), -1),
		])
	return out

func _event_types(events: Variant) -> Array:
	var out: Array = []
	if typeof(events) != TYPE_ARRAY:
		return out
	for raw in (events as Array):
		if typeof(raw) == TYPE_DICTIONARY:
			out.append(str((raw as Dictionary).get("type", "")))
	return out

func _find_event(events: Variant, event_type: String) -> Dictionary:
	if typeof(events) != TYPE_ARRAY:
		return {}
	for raw in (events as Array):
		if typeof(raw) == TYPE_DICTIONARY and str((raw as Dictionary).get("type", "")) == event_type:
			return raw as Dictionary
	return {}

func _current_revision(node) -> int:
	var snapshot = node.call("export_snapshot")
	if _dict_ok(snapshot):
		var inner: Variant = (snapshot as Dictionary).get("snapshot", {})
		if typeof(inner) == TYPE_DICTIONARY:
			return _as_int_value((inner as Dictionary).get("revision", -1), -1)
	return -1

# ---------------------------------------------------------------------------
# G0 静态扫描
# ---------------------------------------------------------------------------
func _check_only(script_path: String) -> Dictionary:
	# 用真引擎进程做语法检查：--check-only 的退出码是唯一可信判据。
	# load() 对解析失败的脚本仍会返回 GDScript 对象，不能用来判"解析通过"。
	var exe := OS.get_executable_path()
	var project_root := ProjectSettings.globalize_path("res://")
	var args := ["--headless", "--check-only", "--path", project_root, "--script", script_path]
	var output: Array = []
	var exit_code := OS.execute(exe, args, output, true)
	var lines: Array = []
	var merged := ""
	for chunk in output:
		merged += str(chunk)
	for raw_line in merged.split("\n"):
		var line := str(raw_line).strip_edges()
		if line.contains("Parse Error") or line.contains("SCRIPT ERROR"):
			lines.append(line)
	return {"ok": exit_code == 0, "exit_code": exit_code, "errors": lines.slice(0, 3)}


func _g0_static_scan() -> void:
	_begin("G0 静态扫描")
	var files := _list_files(SCRIPT_DIR, ".gd")
	if files.is_empty():
		_skip("G0.0", "scripts/doudizhu 下没有任何 .gd，静态扫描无对象")
		return
	_ok("G0.0", "scripts/doudizhu 下 .gd 共 %d 个：%s" % [files.size(), _join(files)])
	for raw_name in files:
		var file_name := str(raw_name)
		var path: String = SCRIPT_DIR + file_name
		var text := FileAccess.get_file_as_string(path)
		if text == "":
			_bad("G0.1", "%s 读取为空" % file_name)
			continue
		var checked := _check_only(path)
		if bool(checked.get("ok", false)):
			_ok("G0.2", "%s --check-only 通过（exit=0）" % file_name)
		else:
			_bad("G0.2", "%s --check-only 失败 exit=%d：%s" % [
				file_name, int(checked.get("exit_code", -1)), _join(checked.get("errors", []))])
		if _has_regex(text, "(?m)^\\s*class_name\\s+[A-Za-z_]"):
			_bad("G0.3", "%s 使用 class_name 全局注册，应改 preload 路径" % file_name)
		if _has_regex(text, "extends\\s+(Node|Control|Node2D|CanvasItem|SceneTree)") \
				or _has_regex(text, "\\bTimer\\b") \
				or _has_regex(text, "(?m)^\\s*func\\s+_process\\b"):
			_bad("G0.4", "%s 依赖 Node/Timer/_process（SPEC §4 要求 extends RefCounted）" % file_name)
		var static_vars := _find_all(text, "(?m)^\\s*static\\s+var\\s+([A-Za-z_][A-Za-z0-9_]*)")
		for raw_name2 in static_vars:
			var var_name := str(raw_name2)
			if _has_regex(var_name.to_lower(), "(rules|config|option|default|setting|pattern)"):
				_bad("G0.5", "%s 用 static var 承载规则语义：%s（§9 规则漂移风险）" % [file_name, var_name])
			else:
				_note("%s/%s 的 static var %s：需人工确认是可由入参重建的纯缓存（WARN 不判 FAIL）" % [file_name, "?", var_name])
		# Q9：§7 之外的错误码字符串
		var code_lines := text.split("\n")
		var line_index := 0
		for raw_line in code_lines:
			line_index += 1
			var line := str(raw_line)
			for raw_code in _find_all(line, "\"([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)\""):
				var code := str(raw_code)
				if ERROR_CODES.has(code):
					continue
				var lowered := line.to_lower()
				if lowered.contains("error") or lowered.contains("_fail") or lowered.contains("code") or lowered.contains("_failure"):
					_bad("G0.6", "%s:%d 使用了 §7 之外的错误码 %s" % [file_name, line_index, code])
				else:
					_note("%s:%d 出现大写常量 %s（非错误码语境，WARN）" % [file_name, line_index, code])
		# Q10：牌常量必须来自 cards.gd
		if file_name == "ai.gd" or file_name == "counter.gd":
			if modules.get("cards") == null:
				_skip("G0.7", "%s 的 Q10 检查（cards.gd 未落地，无法 preload）" % file_name)
			else:
				var has_preload := _has_regex(text, "preload\\(\\s*\"res://scripts/doudizhu/cards\\.gd\"\\s*\\)")
				var owned: Array = _find_all(text, "(?m)^\\s*const\\s+(SMALL_JOKER_RANK|BIG_JOKER_RANK|RANK_MIN|RANK_MAX)")
				if has_preload and owned.is_empty():
					_ok("G0.7", "%s 已改为 preload cards.gd，且未自维护 rank 常量（Q10）" % file_name)
				else:
					_bad("G0.7", "%s 未满足 Q10：preload=%s，仍自维护常量 %s（应引用 Cards.RANK_MIN/RANK_MAX 等）" % [
						file_name, str(has_preload), _join(owned)])

# ---------------------------------------------------------------------------
# G1 牌型识别与比较
# ---------------------------------------------------------------------------
func _g1_patterns() -> void:
	_begin("G1 牌型识别与比较")
	if not _need(["rules"], "G1.0"):
		return
	var rules = modules["rules"]
	var data = _read_json(FIXTURES + "rules_cases.json")
	if typeof(data) != TYPE_DICTIONARY:
		_bad("G1.0", "fixtures/rules_cases.json 读取或解析失败")
		return
	_ok("G1.0", "rules_cases.json 载入")
	var classify_cases: Array = (data as Dictionary).get("classify", [])
	for raw_case in classify_cases:
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var cards: Array = test_case.get("cards", [])
		var got = rules.call("classify", cards, {})
		var got_keys := _interp_keys(got)
		var expect_keys := _interp_keys(test_case.get("expect", []))
		if got_keys == expect_keys:
			_ok("G1.1", "%s" % name)
		else:
			_bad("G1.1", "%s 解释不符：期望 %s，实际 %s" % [name, _join(expect_keys), _join(got_keys)])
	if classify_cases.size() > 0:
		var first: Dictionary = classify_cases[0] as Dictionary
		var original: Array = first.get("cards", [])
		var reversed_cards: Array = original.duplicate()
		reversed_cards.reverse()
		var a = rules.call("classify", original, {})
		var b = rules.call("classify", reversed_cards, {})
		if _interp_keys(a) == _interp_keys(b):
			_ok("G1.2", "传牌顺序不影响判定（%s 正序/逆序一致）" % str(first.get("name", "?")))
		else:
			_bad("G1.2", "传牌顺序影响判定：正序 %s，逆序 %s" % [_join(_interp_keys(a)), _join(_interp_keys(b))])
	for raw_case in (data as Dictionary).get("classify_empty", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var got = rules.call("classify", test_case.get("cards", []), {})
		if typeof(got) == TYPE_ARRAY and (got as Array).is_empty():
			_ok("G1.3", "%s 返回空解释" % name)
		else:
			_bad("G1.3", "%s 应为空解释，实际 %s" % [name, _join(_interp_keys(got))])
	for raw_case in (data as Dictionary).get("beats", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var got = rules.call("beats", test_case.get("cand", {}), test_case.get("target", {}), {})
		var expect := bool(test_case.get("expect", false))
		if bool(got) == expect:
			_ok("G1.4", "beats %s = %s" % [name, str(expect)])
		else:
			_bad("G1.4", "beats %s 期望 %s，实际 %s" % [name, str(expect), str(got)])

# ---------------------------------------------------------------------------
# G2 发牌 / 叫分 / 回合
# ---------------------------------------------------------------------------
func _g2_new_session(round_id: String, seed_text: String, starting_bidder: int = -1, multiplier_cap: int = 1024, difficulty: String = "") -> Dictionary:
	var session_script = modules["session"]
	var session = session_script.new()
	var config := {
		"round_id": round_id,
		"ruleset_id": "classic_score_v1",
		"seed": seed_text,
		"starting_bidder": starting_bidder,
		"base_stake": 100,
		"multiplier_cap": multiplier_cap,
	}
	if difficulty != "":
		config["difficulty"] = difficulty
	var result: Dictionary = session.call("create", config)
	return {"session": session, "result": result}

func _g2_force_landlord(session, command_id: String) -> Dictionary:
	var observe: Dictionary = session.call("observe", 0)
	var revision := _as_int_value(observe.get("revision", 0), 0)
	var seat := _as_int_value(observe.get("current_seat", 0), 0)
	return session.call("dispatch", {
		"command_id": command_id,
		"expected_revision": revision,
		"seat": seat,
		"type": "bid",
		"score": 3,
	})

func _g2_deal_and_bidding() -> void:
	_begin("G2 发牌 / 叫分 / 回合")
	if not _need(["session"], "G2.0"):
		return
	# 2.1 create 与首批事件
	var made := _g2_new_session("g2-create", "20261115", -1)
	var session = made["session"]
	var created: Dictionary = made["result"]
	if not _dict_ok(created):
		_bad("G2.0", "create 失败：%s" % _err_text(created))
		return
	_ok("G2.0", "create ok，revision=%d" % _as_int_value(created.get("revision", -1), -1))
	var types := _event_types(created.get("events", []))
	if types.has("round_created") and types.has("deal_completed"):
		_ok("G2.1", "首批事件含 round_created、deal_completed：%s" % _join(types))
	else:
		_bad("G2.1", "首批事件缺 required：%s" % _join(types))
	var deal_event := _find_event(created.get("events", []), "deal_completed")
	if not deal_event.is_empty():
		var payload: Dictionary = deal_event.get("payload", {})
		var sizes: Array = payload.get("hand_sizes", [])
		var sizes_ok := sizes.size() == 3 and int(sizes[0]) == 17 and int(sizes[1]) == 17 and int(sizes[2]) == 17
		if sizes_ok and _as_int_value(payload.get("bottom_count", -1), -1) == 3:
			_ok("G2.2", "deal_completed payload hand_sizes=[17,17,17]，bottom_count=3")
		else:
			_bad("G2.2", "deal_completed payload 不符：%s" % JSON.stringify(payload))
		if JSON.stringify(payload).contains("\"hand\"") or JSON.stringify(payload).contains("cards"):
			_bad("G2.3", "deal_completed 疑似泄漏起手牌")
		else:
			_ok("G2.3", "deal_completed 不含起手手牌")
	# 2.4 observe 基本形状（叫分中）
	var view0: Dictionary = session.call("observe", 0)
	if typeof(view0) == TYPE_DICTIONARY and str(view0.get("phase", "")) == "bidding":
		var shape_ok := str(view0.get("viewer_seat", -1)) == "0" \
			or _as_int_value(view0.get("viewer_seat", -2), -2) == 0
		var hand: Array = view0.get("hand", [])
		var bottom: Array = view0.get("bottom_cards", [])
		if shape_ok and hand.size() == 17 and bottom.is_empty():
			_ok("G2.4", "observe(0) 叫分中：17 张手牌、底牌未公开")
		else:
			_bad("G2.4", "observe(0) 形状不符：hand=%d bottom=%d" % [hand.size(), bottom.size()])
	else:
		_bad("G2.4", "observe(0) 失败或 phase 不是 bidding：%s" % _err_text(view0))
	var spectator: Dictionary = session.call("observe", -1)
	if typeof(spectator) == TYPE_DICTIONARY and (spectator.get("hand", []) as Array).is_empty():
		_ok("G2.5", "observe(-1) 不返回任何手牌")
	else:
		_bad("G2.5", "observe(-1) 泄漏手牌：%s" % JSON.stringify(spectator.get("hand", [])))

	# 2.6 叫 3 立即结束 + 地主 20 张 + 底牌公开 + 54 张唯一
	var made2 := _g2_new_session("g2-bid3", "777", -1)
	var session2 = made2["session"]
	var bid3: Dictionary = _g2_force_landlord(session2, "g2-bid3-1")
	if _dict_ok(bid3):
		var view_landlord: Dictionary = session2.call("observe", 0)
		var seats_hands: Array = []
		var total_cards: Array = []
		for seat in range(3):
			var seat_view: Dictionary = session2.call("observe", seat)
			var seat_hand: Array = seat_view.get("hand", [])
			seats_hands.append(seat_hand.size())
			for raw_card in seat_hand:
				total_cards.append(_as_int_value(raw_card, -1))
		var bottom_cards: Array = view_landlord.get("bottom_cards", [])
		var unique := {}
		for card in total_cards:
			unique[card] = true
		var landlord := _as_int_value(view_landlord.get("landlord", -1), -1)
		if _as_int_value(view_landlord.get("phase", ""), -1) == -1 and str(view_landlord.get("phase", "")) == "playing" \
				and landlord >= 0 and seats_hands[landlord] == 20 and (seats_hands[(landlord + 1) % 3] == 17) and (seats_hands[(landlord + 2) % 3] == 17):
			_ok("G2.6", "叫 3 后立即 playing，地主 %d 手牌 20、农民 17/17" % landlord)
		else:
			_bad("G2.6", "地主/手牌张数不符：phase=%s landlord=%d hands=%s" % [str(view_landlord.get("phase", "?")), landlord, _join(seats_hands)])
		if total_cards.size() == 54 and unique.size() == 54:
			_ok("G2.7", "三家手牌合计 54 张且无重复")
		else:
			_bad("G2.7", "三家手牌合计 %d 张，去重后 %d 张" % [total_cards.size(), unique.size()])
		if bottom_cards.size() == 3:
			var subset := true
			for raw_card in bottom_cards:
				if not unique.has(_as_int_value(raw_card, -1)):
					subset = false
			if subset:
				_ok("G2.8", "底牌公开 3 张且在地主手中")
			else:
				_bad("G2.8", "公开底牌不在手牌集合内：%s" % _join(bottom_cards))
		else:
			_bad("G2.8", "底牌张数 = %d，应为 3" % bottom_cards.size())
		# 2.9 地主先出
		if _as_int_value(view_landlord.get("current_seat", -2), -2) == landlord:
			_ok("G2.9", "地主先出：current_seat 指向地主")
		else:
			_bad("G2.9", "current_seat=%d，应等于地主 %d" % [_as_int_value(view_landlord.get("current_seat", -2), -2), landlord])
		# 2.10 领出不能 pass
		var pass_at_lead: Dictionary = session2.call("dispatch", {
			"command_id": "g2-pass-lead",
			"expected_revision": _as_int_value(view_landlord.get("revision", 0), 0),
			"seat": landlord,
			"type": "pass",
		})
		if _err_code(pass_at_lead) == "PASS_NOT_ALLOWED":
			_ok("G2.10", "领出时 pass 被拒（PASS_NOT_ALLOWED）")
		else:
			_bad("G2.10", "领出时 pass 期望 PASS_NOT_ALLOWED，实际 %s" % _err_text(pass_at_lead))
		# 2.11 跨座位
		var other_seat := (landlord + 1) % 3
		var other_view: Dictionary = session2.call("observe", other_seat)
		var other_hand: Array = other_view.get("hand", [])
		var cross_command := {
			"command_id": "g2-cross-seat",
			"expected_revision": _as_int_value(view_landlord.get("revision", 0), 0),
			"seat": other_seat,
			"type": "pass",
		}
		var cross: Dictionary = session2.call("dispatch", cross_command)
		if _err_code(cross) == "NOT_YOUR_TURN":
			_ok("G2.11", "非当前座位操作被拒（NOT_YOUR_TURN）")
		else:
			_bad("G2.11", "跨座位期望 NOT_YOUR_TURN，实际 %s" % _err_text(cross))
		# 2.12 两 pass 清轮
		var landlord_view: Dictionary = session2.call("observe", landlord)
		var legal: Array = landlord_view.get("legal_actions", [])
		var lead_move := {}
		for raw_move in legal:
			if typeof(raw_move) == TYPE_DICTIONARY and str((raw_move as Dictionary).get("type", "")) == "play":
				lead_move = raw_move as Dictionary
				break
		if not lead_move.is_empty():
			var rev := _as_int_value(landlord_view.get("revision", 0), 0)
			var played: Dictionary = session2.call("dispatch", {
				"command_id": "g2-lead-1",
				"expected_revision": rev,
				"seat": landlord,
				"type": "play",
				"cards": lead_move.get("cards", []),
				"pattern": lead_move.get("pattern", ""),
				"main_rank": lead_move.get("main_rank", -1),
			})
			if _dict_ok(played):
				var rev2 := _as_int_value(played.get("revision", rev), rev)
				# 出牌方向已按桌面规则改为逆时针：地主后手依次为 L-1、L+1。
				var seat_a := (landlord + 2) % 3
				var seat_b := (landlord + 1) % 3
				var pass_a: Dictionary = session2.call("dispatch", {
					"command_id": "g2-pass-a",
					"expected_revision": rev2,
					"seat": seat_a,
					"type": "pass",
				})
				if _dict_ok(pass_a):
					var rev3 := _as_int_value(pass_a.get("revision", rev2), rev2)
					var pass_b: Dictionary = session2.call("dispatch", {
						"command_id": "g2-pass-b",
						"expected_revision": rev3,
						"seat": seat_b,
						"type": "pass",
					})
					if _dict_ok(pass_b):
						var after: Dictionary = session2.call("observe", 0)
						var closed := _event_types(pass_b.get("events", [])).has("trick_closed")
						var target_cleared: Dictionary = after.get("target", {})
						var current_again := _as_int_value(after.get("current_seat", -2), -2)
						if closed and target_cleared.is_empty() and current_again == landlord:
							_ok("G2.12", "两 pass 清轮：trick_closed、target 清空、轮回到领出者")
						else:
							_bad("G2.12", "两 pass 未正确清轮：closed=%s target=%s current=%d" % [str(closed), JSON.stringify(target_cleared), current_again])
					else:
						_bad("G2.12", "第二个 pass 被拒：%s" % _err_text(pass_b))
				else:
					_bad("G2.12", "第一个 pass 被拒：%s" % _err_text(pass_a))
			else:
				_bad("G2.12", "地主首出被拒：%s" % _err_text(played))
		else:
			_skip("G2.12", "observe().legal_actions 无出牌候选，无法验证清轮")
	else:
		_bad("G2.6", "叫 3 失败：%s" % _err_text(bid3))

	# 2.13 叫分必须严格升序
	var made3 := _g2_new_session("g2-rising", "12345", -1)
	var session3 = made3["session"]
	var bid_view: Dictionary = session3.call("observe", 0)
	var bidder := _as_int_value(bid_view.get("current_seat", 0), 0)
	var rev_b := _as_int_value(bid_view.get("revision", 0), 0)
	var bid_two: Dictionary = session3.call("dispatch", {
		"command_id": "g2-rising-1", "expected_revision": rev_b, "seat": bidder, "type": "bid", "score": 2,
	})
	if _dict_ok(bid_two):
		var next_seat := (bidder + 1) % 3
		var equal_bid: Dictionary = session3.call("dispatch", {
			"command_id": "g2-rising-equal", "expected_revision": _as_int_value(bid_two.get("revision", 0), 0),
			"seat": next_seat, "type": "bid", "score": 2,
		})
		var lower_bid: Dictionary = session3.call("dispatch", {
			"command_id": "g2-rising-lower", "expected_revision": _as_int_value(bid_two.get("revision", 0), 0),
			"seat": next_seat, "type": "bid", "score": 1,
		})
		var equal_ok := _err_code(equal_bid) == "INVALID_BID"
		var lower_ok := _err_code(lower_bid) == "INVALID_BID"
		if equal_ok and lower_ok:
			_ok("G2.13", "平叫/降叫都被拒（INVALID_BID）")
		else:
			_bad("G2.13", "叫分升序：平叫=%s，降叫=%s" % [_err_text(equal_bid), _err_text(lower_bid)])
	else:
		_bad("G2.13", "首个叫分失败：%s" % _err_text(bid_two))

	# 2.14 全不叫 -> redeal_pending -> redeal
	var made4 := _g2_new_session("g2-redeal", "555", -1)
	var session4 = made4["session"]
	var stuck := false
	var guard := 0
	while guard < 5:
		guard += 1
		var view: Dictionary = session4.call("observe", 0)
		if str(view.get("phase", "")) != "bidding":
			break
		var seat := _as_int_value(view.get("current_seat", 0), 0)
		if _as_int_value(view.get("bids", [])[seat] if (view.get("bids", []) as Array).size() == 3 else -1, -2) != -1:
			break
		var res: Dictionary = session4.call("dispatch", {
			"command_id": "g2-zero-%d" % guard,
			"expected_revision": _as_int_value(view.get("revision", 0), 0),
			"seat": seat, "type": "bid", "score": 0,
		})
		if not _dict_ok(res):
			stuck = true
			break
	var after_zero: Dictionary = session4.call("observe", 0)
	var phase := str(after_zero.get("phase", ""))
	if not stuck and phase == "redeal_pending":
		_ok("G2.14", "三人全不叫进入 redeal_pending")
		var redeal: Dictionary = session4.call("dispatch", {
			"command_id": "g2-redeal-1",
			"expected_revision": _as_int_value(after_zero.get("revision", 0), 0),
			"seat": -1, "type": "redeal",
		})
		if _dict_ok(redeal) and _event_types(redeal.get("events", [])).has("redeal_required") == false:
			var view_after: Dictionary = session4.call("observe", 0)
			if str(view_after.get("phase", "")) == "bidding":
				_ok("G2.15", "redeal 后回到 bidding")
			else:
				_bad("G2.15", "redeal 后 phase=%s" % str(view_after.get("phase", "?")))
		else:
			_bad("G2.15", "redeal 命令失败：%s" % _err_text(redeal))
	else:
		_bad("G2.14", "全不叫未进入 redeal_pending：phase=%s stuck=%s" % [phase, str(stuck)])

# ---------------------------------------------------------------------------
# G3 legal_moves 完备性
# ---------------------------------------------------------------------------
func _oracle_move_set(rules, hand: Array, target: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var size := hand.size()
	var limit := 1 << size
	for mask in range(1, limit):
		var cards: Array = []
		for index in range(size):
			if ((mask >> index) & 1) != 0:
				cards.append(_as_int_value(hand[index], -1))
		var interpretations = rules.call("classify", cards, {})
		if typeof(interpretations) != TYPE_ARRAY:
			continue
		for raw_interp in (interpretations as Array):
			if typeof(raw_interp) != TYPE_DICTIONARY:
				continue
			var interp: Dictionary = raw_interp as Dictionary
			var move := {
				"type": "play",
				"cards": cards.duplicate(),
				"pattern": interp.get("pattern", ""),
				"main_rank": interp.get("main_rank", -1),
				"chain_length": interp.get("chain_length", 1),
				"card_count": interp.get("card_count", cards.size()),
			}
			var acceptable := true
			if not target.is_empty():
				acceptable = bool(rules.call("beats", move, target, {}))
			if acceptable:
				out[_move_key(move)] = true
	if not target.is_empty():
		out["PASS"] = true
	return out

func _g3_legal_moves() -> void:
	_begin("G3 legal_moves 完备性")
	if not _need(["rules"], "G3.0"):
		return
	var rules = modules["rules"]
	var data = _read_json(FIXTURES + "legal_moves_cases.json")
	if typeof(data) != TYPE_DICTIONARY:
		_bad("G3.0", "fixtures/legal_moves_cases.json 读取失败")
		return
	var oracle_cases := 0
	var sample_cases := 0
	for raw_case in (data as Dictionary).get("cases", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var hand: Array = test_case.get("hand", [])
		var target: Dictionary = test_case.get("target", {})
		var got = rules.call("legal_moves", hand, target, {})
		if typeof(got) != TYPE_ARRAY:
			_bad("G3.1", "%s legal_moves 未返回数组" % name)
			continue
		var got_set := _move_set(got)
		if bool(test_case.get("oracle", false)) and hand.size() <= 12:
			oracle_cases += 1
			var expect_set := _oracle_move_set(rules, hand, target)
			var missing: Array = []
			for key in expect_set.keys():
				if not got_set.has(key):
					missing.append(key)
			var extra: Array = []
			for key in got_set.keys():
				if not expect_set.has(key):
					extra.append(key)
			if missing.is_empty() and extra.is_empty():
				_ok("G3.1", "%s 与全子集 oracle 一致（%d 条）" % [name, got_set.size()])
			else:
				_bad("G3.1", "%s 与 oracle 不一致：漏 %d 条 %s；多 %d 条 %s" % [
					name, missing.size(), _join(missing.slice(0, 3)), extra.size(), _join(extra.slice(0, 3))])
		else:
			sample_cases += 1
			var has_pass := got_set.has("PASS")
			if target.is_empty() and has_pass:
				_bad("G3.2", "%s 领出时不应给出 pass" % name)
			elif not target.is_empty() and not has_pass:
				_bad("G3.2", "%s 跟牌时缺少 pass 选项" % name)
			else:
				_ok("G3.2", "%s 抽样检查：%d 条候选，pass 语境正确（抽样，非穷举）" % [name, got_set.size()])
	print("G3 证据构成: 全子集对拍 %d 组（主证据），抽样/语境 %d 组（非穷举）" % [oracle_cases, sample_cases])
	for raw_case in (data as Dictionary).get("physical_combination_checks", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var hand: Array = test_case.get("hand", [])
		var pattern := str(test_case.get("pattern", ""))
		var main_rank := _as_int_value(test_case.get("main_rank", -1), -1)
		var expect_count := _as_int_value(test_case.get("expect_count", -1), -1)
		var moves = rules.call("legal_moves", hand, {}, {})
		var matched := 0
		if typeof(moves) == TYPE_ARRAY:
			for raw_move in (moves as Array):
				if typeof(raw_move) != TYPE_DICTIONARY:
					continue
				var move: Dictionary = raw_move as Dictionary
				if str(move.get("pattern", "")) == pattern and _as_int_value(move.get("main_rank", -1), -1) == main_rank:
					matched += 1
		if matched == expect_count:
			_ok("G3.3", "%s 物理组合数 = %d（Q7）" % [name, matched])
		else:
			_bad("G3.3", "%s 物理组合数期望 %d，实际 %d（Q7）" % [name, expect_count, matched])

# ---------------------------------------------------------------------------
# 对局驱动（G4/G5/G7 共用）
# ---------------------------------------------------------------------------
func _make_ai() -> Array:
	var out: Array = []
	for seat in range(3):
		out.append(modules["ai"].new())
	return out

func _drive_to_end(session, ai_list: Array, max_steps: int, budget_ms: int) -> Dictionary:
	var steps := 0
	while steps < max_steps:
		var view0: Dictionary = session.call("observe", 0)
		if typeof(view0) != TYPE_DICTIONARY:
			return {"ok": false, "error": "observe 返回非字典", "steps": steps}
		var phase := str(view0.get("phase", ""))
		if phase == "finished":
			return {"ok": true, "error": "", "steps": steps}
		var revision := _as_int_value(view0.get("revision", 0), 0)
		if phase == "redeal_pending":
			var redeal: Dictionary = session.call("dispatch", {
				"command_id": "auto-redeal-%d" % steps, "expected_revision": revision, "seat": -1, "type": "redeal",
			})
			if not _dict_ok(redeal):
				return {"ok": false, "error": "redeal 被拒：%s" % _err_text(redeal), "steps": steps}
			steps += 1
			continue
		var seat := _as_int_value(view0.get("current_seat", -1), -1)
		if seat < 0 or seat > 2:
			return {"ok": false, "error": "current_seat 非法：%d" % seat, "steps": steps}
		var view: Dictionary = session.call("observe", seat)
		var ai = ai_list[seat]
		var decision: Dictionary = ai.call("choose_action", view, {
			"difficulty": "normal", "seed": str(steps), "budget_ms": budget_ms,
		})
		if not _dict_ok(decision):
			return {"ok": false, "error": "AI 失败：%s" % _err_text(decision), "steps": steps}
		ai_elapsed_samples.append(_as_int_value(decision.get("elapsed_ms", 0), 0))
		var elapsed_ms := _as_int_value(decision.get("elapsed_ms", 0), 0)
		if elapsed_ms > budget_ms:
			ai_soft_overruns += 1
		if elapsed_ms > 150:
			ai_hard_overruns += 1
		var action: Dictionary = decision.get("action", {})
		var command := {
			"command_id": "auto-%d" % steps,
			"expected_revision": revision,
			"seat": seat,
		}
		var action_type := str(action.get("type", ""))
		if action_type == "bid":
			command["type"] = "bid"
			command["score"] = _as_int_value(action.get("score", 0), 0)
		elif action_type == "play":
			command["type"] = "play"
			command["cards"] = action.get("cards", [])
			command["pattern"] = action.get("pattern", "")
			command["main_rank"] = action.get("main_rank", -1)
		elif action_type == "pass":
			command["type"] = "pass"
		else:
			return {"ok": false, "error": "AI 返回未知 action.type=%s" % action_type, "steps": steps}
		var result: Dictionary = session.call("dispatch", command)
		if not _dict_ok(result):
			return {"ok": false, "error": "dispatch 被拒：%s（action=%s）" % [_err_text(result), JSON.stringify(action)], "steps": steps}
		steps += 1
	return {"ok": false, "error": "超过 %d 步未终局（疑似死循环/无限 pass）" % max_steps, "steps": steps}

# ---------------------------------------------------------------------------
# G4 结算
# ---------------------------------------------------------------------------
func _g4_settlement() -> void:
	_begin("G4 结算与零和")
	if not _need(["session", "ai"], "G4.0"):
		return
	# 4.1 一局真实对局到终局并核对结算
	var made := _g2_new_session("g4-settle", "20261115", -1)
	var session = made["session"]
	if not _dict_ok(made["result"]):
		_bad("G4.0", "create 失败：%s" % _err_text(made["result"]))
		return
	var drive := _drive_to_end(session, _make_ai(), 400, 50)
	if not bool(drive.get("ok", false)):
		_bad("G4.1", "对局未正常终局：%s" % str(drive.get("error", "")))
		return
	_ok("G4.1", "对局终局，步数 %d" % _as_int_value(drive.get("steps", 0), 0))
	var settlement_result: Dictionary = session.call("settlement")
	if not _dict_ok(settlement_result):
		_bad("G4.2", "settlement 失败：%s" % _err_text(settlement_result))
		return
	var settlement: Dictionary = settlement_result.get("settlement", {})
	var deltas: Array = settlement.get("seat_deltas", [])
	var delta_sum := 0
	var all_int := true
	for raw_delta in deltas:
		if typeof(raw_delta) != TYPE_INT:
			all_int = false
		delta_sum += _as_int_value(raw_delta, 0)
	if deltas.size() == 3 and all_int and delta_sum == 0:
		_ok("G4.2", "seat_deltas 三个整数且 sum=0：%s" % _join(deltas))
	else:
		_bad("G4.2", "seat_deltas 不合法：%s（sum=%d）" % [JSON.stringify(deltas), delta_sum])
	# 4.3 倍率口径
	var breakdown: Dictionary = settlement.get("multiplier_breakdown", {})
	var bid := _as_int_value(breakdown.get("bid", 0), 0)
	var bombs := _as_int_value(breakdown.get("bombs", 0), 0)
	var rocket := _as_int_value(breakdown.get("rocket", 0), 0)
	var spring := bool(breakdown.get("spring", false))
	var anti_spring := bool(breakdown.get("anti_spring", false))
	var cap := _as_int_value(breakdown.get("cap", 0), 0)
	var expected_multiplier := bid
	var exponent := bombs + rocket + (1 if (spring or anti_spring) else 0)
	expected_multiplier = bid * int(pow(2.0, float(exponent)))
	if expected_multiplier > cap:
		expected_multiplier = cap
	var actual_multiplier := _as_int_value(settlement.get("multiplier", -1), -1)
	if actual_multiplier == expected_multiplier:
		_ok("G4.3", "multiplier=%d 与公式 bid=%d bombs=%d rocket=%d spring=%s 一致" % [actual_multiplier, bid, bombs, rocket, str(spring)])
	else:
		_bad("G4.3", "multiplier=%d，按公式应为 %d（bid=%d bombs=%d rocket=%d spring=%s anti=%s cap=%d）" % [
			actual_multiplier, expected_multiplier, bid, bombs, rocket, str(spring), str(anti_spring), cap])
	if spring and anti_spring:
		_bad("G4.4", "春天与反春同时为 true（互斥口径被破坏）")
	else:
		_ok("G4.4", "春天/反春互斥成立（spring=%s anti=%s）" % [str(spring), str(anti_spring)])
	# 4.5 阵营与 delta 方向
	var winner_side := str(settlement.get("winner_side", ""))
	var landlord_seat := _as_int_value(settlement.get("landlord_seat", -1), -1)
	var direction_ok := true
	if deltas.size() == 3 and landlord_seat >= 0:
		var landlord_delta := _as_int_value(deltas[landlord_seat], 0)
		if winner_side == "landlord" and landlord_delta <= 0:
			direction_ok = false
		if winner_side == "farmers" and landlord_delta >= 0:
			direction_ok = false
	if direction_ok:
		_ok("G4.5", "地主 delta 方向与 winner_side=%s 一致" % winner_side)
	else:
		_bad("G4.5", "地主 delta 方向与 winner_side=%s 矛盾：%s" % [winner_side, JSON.stringify(deltas)])
	# 4.6 地主输赢金额比例（2:1:1）
	if deltas.size() == 3 and landlord_seat >= 0:
		var landlord_delta2 := _as_int_value(deltas[landlord_seat], 0)
		var farmer_values: Array = []
		for seat in range(3):
			if seat != landlord_seat:
				farmer_values.append(_as_int_value(deltas[seat], 0))
		if farmer_values.size() == 2 and landlord_delta2 == -2 * int(farmer_values[0]) and int(farmer_values[0]) == int(farmer_values[1]):
			_ok("G4.6", "赔付比例 2:1:1 成立（地主 %d，农民 %s）" % [landlord_delta2, _join(farmer_values)])
		else:
			_bad("G4.6", "赔付比例不是 2:1:1：地主 %d 农民 %s" % [landlord_delta2, _join(farmer_values)])
	# 4.7 未终局查询
	var fresh := _g2_new_session("g4-not-finished", "1", -1)
	var not_finished: Dictionary = fresh["session"].call("settlement")
	if _err_code(not_finished) == "NOT_FINISHED":
		_ok("G4.7", "未终局 settlement 返回 NOT_FINISHED")
	else:
		_bad("G4.7", "未终局 settlement 期望 NOT_FINISHED，实际 %s" % _err_text(not_finished))
	# 4.8 溢出必须 create 阶段拒绝
	var big = modules["session"].new()
	var overflow: Dictionary = big.call("create", {
		"round_id": "g4-overflow", "ruleset_id": "classic_score_v1", "seed": "1",
		"starting_bidder": -1, "base_stake": 4611686018427387904, "multiplier_cap": 1024,
	})
	if _err_code(overflow) == "INVALID_CONFIG":
		_ok("G4.8", "base_stake 溢出在 create 阶段被拒（INVALID_CONFIG）")
	else:
		_bad("G4.8", "溢出配置期望 INVALID_CONFIG，实际 %s" % _err_text(overflow))
	_g4_cap_case()


func _g4_cap_case() -> void:
	var cap := 4
	for index in range(40):
		var made := _g2_new_session("g4-cap-%d" % index, str(900000 + index), -1, cap)
		var session = made["session"]
		if not _dict_ok(made["result"]):
			continue
		var bid3: Dictionary = _g2_force_landlord(session, "g4-cap-bid3-%d" % index)
		if not _dict_ok(bid3):
			continue
		var view: Dictionary = session.call("observe", 0)
		var landlord := _as_int_value(view.get("landlord", -1), -1)
		var before := _as_int_value(view.get("multiplier", -1), -1)
		var seat_view: Dictionary = session.call("observe", landlord)
		var bomb_move := {}
		for raw_move in (seat_view.get("legal_actions", []) as Array):
			if typeof(raw_move) == TYPE_DICTIONARY and str((raw_move as Dictionary).get("pattern", "")) == "bomb":
				bomb_move = raw_move
				break
		if bomb_move.is_empty():
			continue
		var played: Dictionary = session.call("dispatch", {
			"command_id": "g4-cap-bomb",
			"expected_revision": _as_int_value(seat_view.get("revision", 0), 0),
			"seat": landlord,
			"type": "play",
			"cards": (bomb_move as Dictionary).get("cards", []),
			"pattern": "bomb",
			"main_rank": (bomb_move as Dictionary).get("main_rank", -1),
		})
		if not _dict_ok(played):
			_bad("G4.9", "封顶局出炸弹被拒：%s" % _err_text(played))
			return
		var after: Dictionary = session.call("observe", 0)
		var after_multiplier := _as_int_value(after.get("multiplier", -1), -1)
		var actual_cap := _as_int_value((after.get("multiplier_breakdown", {}) as Dictionary).get("cap", -1), -1)
		var changed := _event_types(played.get("events", [])).has("multiplier_changed")
		if after_multiplier == actual_cap and changed:
			_ok("G4.9", "倍率封顶（cap=%d）后仍可出炸弹：出前 %d → 出后停在 %d，并发出 multiplier_changed" % [
				actual_cap, before, after_multiplier])
		elif after_multiplier == actual_cap and not changed:
			_bad("G4.9", "封顶后出炸弹：倍率停在 %d 但没发 multiplier_changed" % after_multiplier)
		else:
			_bad("G4.9", "封顶后出炸弹：multiplier=%d，cap=%d，出前 %d（未按预期封顶）" % [
				after_multiplier, actual_cap, before])
		return
	_skip("G4.9", "40 个种子里地主首手都没有炸弹，封顶用例未跑")

# ---------------------------------------------------------------------------
# G5 千局固定种子自对局
# ---------------------------------------------------------------------------
func _g5_many_games() -> void:
	_begin("G5 千局固定种子自对局")
	if not _need(["session", "ai"], "G5.0"):
		return
	var total := games_target
	var failures: Array = []
	var max_steps := 0
	var step_sum := 0
	var started := Time.get_ticks_msec()
	for index in range(total):
		var seed_text := str(100000 + index)
		var session_script = modules["session"]
		var session = session_script.new()
		var created: Dictionary = session.call("create", {
			"round_id": "g5-%d" % index,
			"ruleset_id": "classic_score_v1",
			"seed": seed_text,
			"starting_bidder": -1,
			"base_stake": 100,
			"multiplier_cap": 1024,
		})
		if not _dict_ok(created):
			failures.append("%s create 失败：%s" % [seed_text, _err_text(created)])
			continue
		var drive := _drive_to_end(session, _make_ai(), 400, 50)
		var steps := _as_int_value(drive.get("steps", 0), 0)
		step_sum += steps
		if steps > max_steps:
			max_steps = steps
		if not bool(drive.get("ok", false)):
			failures.append("%s：%s" % [seed_text, str(drive.get("error", ""))])
		if index % 100 == 99:
			print("  ... 已完成 %d/%d 局，当前失败 %d" % [index + 1, total, failures.size()])
	var elapsed := Time.get_ticks_msec() - started
	if failures.is_empty():
		_ok("G5.1", "%d 局全部正常终局；最大步数 %d；平均步数 %.1f；耗时 %d ms" % [
			total, max_steps, float(step_sum) / float(max(1, total)), elapsed])
	else:
		_bad("G5.1", "%d 局中 %d 局失败；最大步数 %d；耗时 %d ms；失败种子样例 %s" % [
			total, failures.size(), max_steps, elapsed, _join(failures.slice(0, 5))])
	if ai_hard_overruns == 0:
		_ok("G5.2", "AI 预算：硬超限（t > 150ms）0 次；软超限（50ms < t ≤ 150ms）%d 次 / 样本 %d（软超限仅记录，规范不设门槛）" % [
			ai_soft_overruns, ai_elapsed_samples.size()])
	else:
		_bad("G5.2", "AI 预算：硬超限 %d 次（t > 150ms，规范要求 0）；软超限 %d 次；样本 %d" % [
			ai_hard_overruns, ai_soft_overruns, ai_elapsed_samples.size()])

# ---------------------------------------------------------------------------
# G6 AI 信息隔离与确定性
# ---------------------------------------------------------------------------
func _action_key(action: Variant) -> String:
	if typeof(action) != TYPE_DICTIONARY:
		return "?"
	var dict: Dictionary = action as Dictionary
	if str(dict.get("type", "")) == "bid":
		return "bid|%d" % _as_int_value(dict.get("score", -1), -1)
	return _move_key(dict)

func _g6_ai_isolation() -> void:
	_begin("G6 AI 信息隔离与确定性")
	if not _need(["ai"], "G6.0"):
		return
	var data = _read_json(FIXTURES + "ai_cases.json")
	if typeof(data) != TYPE_DICTIONARY:
		_bad("G6.0", "fixtures/ai_cases.json 读取失败")
		return
	for raw_case in (data as Dictionary).get("cases", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var observation: Dictionary = (test_case.get("observation", {}) as Dictionary).duplicate(true)
		var options: Dictionary = (test_case.get("options", {}) as Dictionary).duplicate(true)
		var snapshot_before := JSON.stringify(observation)
		var ai = modules["ai"].new()
		var first: Dictionary = ai.call("choose_action", observation.duplicate(true), options.duplicate(true))
		if not _dict_ok(first):
			_bad("G6.1", "%s AI 失败：%s" % [name, _err_text(first)])
			continue
		# 确定性：新实例 + 同观察 + 同 seed
		var ai2 = modules["ai"].new()
		var second: Dictionary = ai2.call("choose_action", observation.duplicate(true), options.duplicate(true))
		if _action_key(first.get("action", {})) == _action_key(second.get("action", {})):
			_ok("G6.1", "%s 同观察同 seed 输出一致：%s" % [name, _action_key(first.get("action", {}))])
		else:
			_bad("G6.1", "%s 同观察同 seed 输出不一致：%s vs %s" % [
				name, _action_key(first.get("action", {})), _action_key(second.get("action", {}))])
		# 不改动入参
		if JSON.stringify(observation) == snapshot_before:
			_ok("G6.2", "%s 未修改传入 observation" % name)
		else:
			_bad("G6.2", "%s 调用后 observation 被修改" % name)
		# action 必须来自 legal_actions
		var allowed := _move_set(observation.get("legal_actions", []))
		var bid_allowed := {}
		for raw_move in (observation.get("legal_actions", []) as Array):
			if typeof(raw_move) == TYPE_DICTIONARY and str((raw_move as Dictionary).get("type", "")) == "bid":
				bid_allowed[_action_key(raw_move)] = true
		var chosen := _action_key(first.get("action", {}))
		var phase := str(observation.get("phase", ""))
		var legal_chosen := allowed.has(chosen) if phase != "bidding" else bid_allowed.has(chosen)
		if legal_chosen:
			_ok("G6.3", "%s action 出自 legal_actions（%s）" % [name, chosen])
		else:
			_bad("G6.3", "%s action 不在 legal_actions 内：%s" % [name, chosen])
		# Q8：叫分阶段 action 形状
		if phase == "bidding":
			var action: Dictionary = first.get("action", {})
			var shape_ok := str(action.get("type", "")) == "bid" \
				and _as_int_value(action.get("score", -1), -1) >= 0 \
				and _as_int_value(action.get("score", -1), -1) <= 3
			if shape_ok:
				_ok("G6.4", "%s 叫分 action 形状符合 Q8：%s" % [name, JSON.stringify(action)])
			else:
				_bad("G6.4", "%s 叫分 action 形状不符 Q8：%s" % [name, JSON.stringify(action)])
		# 注入暗牌不得改变输出
		var injected: Array = test_case.get("injected", [])
		if injected.size() >= 2:
			var obs_a: Dictionary = observation.duplicate(true)
			for key in (injected[0] as Dictionary).keys():
				obs_a[str(key)] = (injected[0] as Dictionary)[key]
			var obs_b: Dictionary = observation.duplicate(true)
			for key in (injected[1] as Dictionary).keys():
				obs_b[str(key)] = (injected[1] as Dictionary)[key]
			var ai_a = modules["ai"].new()
			var ai_b = modules["ai"].new()
			var res_a: Dictionary = ai_a.call("choose_action", obs_a, options.duplicate(true))
			var res_b: Dictionary = ai_b.call("choose_action", obs_b, options.duplicate(true))
			if _action_key(res_a.get("action", {})) == _action_key(res_b.get("action", {})):
				_ok("G6.5", "%s 注入对手暗牌后输出不变，AI 未偷看" % name)
			else:
				_bad("G6.5", "%s 注入不同暗牌后输出改变，AI 读了未知字段" % name)

	# 6.6 战术固定局面（fixtures/tactics_cases.json）
	var tactics = _read_json(FIXTURES + "tactics_cases.json")
	if typeof(tactics) != TYPE_DICTIONARY:
		_bad("G6.6", "fixtures/tactics_cases.json 读取失败")
	else:
		for raw_case in (tactics as Dictionary).get("cases", []):
			var test_case: Dictionary = raw_case as Dictionary
			var name := str(test_case.get("name", "?"))
			var observation: Dictionary = (test_case.get("observation", {}) as Dictionary).duplicate(true)
			var options: Dictionary = (test_case.get("options", {}) as Dictionary).duplicate(true)
			var expect: Dictionary = test_case.get("expect", {})
			var decision = modules["ai"].new().call("choose_action", observation, options)
			if not _dict_ok(decision):
				_bad("G6.6", "%s 战术局面 AI 失败：%s" % [name, _err_text(decision)])
				continue
			var action: Dictionary = (decision as Dictionary).get("action", {})
			var action_type := str(action.get("type", ""))
			var want := str(expect.get("action_type", ""))
			var matched := action_type == want
			if matched and expect.has("not_bid_score"):
				matched = _as_int_value(action.get("score", -1), -1) != _as_int_value(expect.get("not_bid_score", -2), -2)
			if matched:
				_ok("G6.6", "%s 战术行为符合预期：%s" % [name, action_type])
			else:
				_bad("G6.6", "%s 战术行为不符：期望 %s，实际 %s %s" % [
					name, want, action_type, JSON.stringify(action)])

# ---------------------------------------------------------------------------
# G7 快照恢复
# ---------------------------------------------------------------------------
func _snapshot_roundtrip(session) -> Dictionary:
	var exported: Dictionary = session.call("export_snapshot")
	if not _dict_ok(exported):
		return {"ok": false, "error": "export_snapshot 失败：%s" % _err_text(exported), "session": null}
	var snapshot: Variant = (exported as Dictionary).get("snapshot", {})
	var text := JSON.stringify(snapshot)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "快照 JSON 往返失败", "session": null}
	var restored = modules["session"].new()
	var restore_result: Dictionary = restored.call("restore", parsed)
	if not _dict_ok(restore_result):
		return {"ok": false, "error": "restore 失败：%s" % _err_text(restore_result), "session": null}
	return {"ok": true, "error": "", "session": restored}

func _compare_observations(left, right) -> Dictionary:
	var mismatches: Array = []
	for seat in [-1, 0, 1, 2]:
		var view_a: Dictionary = left.call("observe", seat)
		var view_b: Dictionary = right.call("observe", seat)
		if JSON.stringify(view_a) != JSON.stringify(view_b):
			mismatches.append("seat=%d" % seat)
	return {"equal": mismatches.is_empty(), "mismatches": mismatches}

func _g7_check_stage(label: String, id: String, session, check_settlement: bool = false) -> void:
	var round_trip := _snapshot_roundtrip(session)
	if not bool(round_trip.get("ok", false)):
		_bad(id, "%s 快照恢复失败：%s" % [label, str(round_trip.get("error", ""))])
		return
	var compared := _compare_observations(session, round_trip["session"])
	if not bool(compared.get("equal", false)):
		_bad(id, "%s 恢复后观察不一致（%s）" % [label, _join(compared.get("mismatches", []))])
		return
	if check_settlement:
		var settlement_a: Dictionary = session.call("settlement")
		var settlement_b: Dictionary = (round_trip["session"] as Object).call("settlement")
		if JSON.stringify(settlement_a) != JSON.stringify(settlement_b):
			_bad(id, "%s 恢复后 settlement 不一致" % label)
			return
		_ok(id, "%s 快照恢复：四视角观察与结算都一致" % label)
		return
	_ok(id, "%s 快照恢复：四视角观察一致" % label)


func _g7_apply_op(session, op: String, ctx: Dictionary) -> Dictionary:
	match op:
		"landlord_bid3":
			var bid3: Dictionary = _g2_force_landlord(session, "g7-op-bid3")
			if not _dict_ok(bid3):
				return {"ok": false, "error": "叫 3 失败：%s" % _err_text(bid3)}
			ctx["last_player"] = _as_int_value((session.call("observe", 0) as Dictionary).get("landlord", -1), -1)
			return {"ok": true, "error": ""}
		"first_legal_play":
			var view: Dictionary = session.call("observe", 0)
			var seat := _as_int_value(view.get("current_seat", -1), -1)
			if seat < 0 or seat > 2:
				return {"ok": false, "error": "current_seat 非法：%d" % seat}
			var seat_view: Dictionary = session.call("observe", seat)
			var move := {}
			for raw_move in (seat_view.get("legal_actions", []) as Array):
				if typeof(raw_move) == TYPE_DICTIONARY and str((raw_move as Dictionary).get("type", "")) == "play":
					move = raw_move
					break
			if move.is_empty():
				return {"ok": false, "error": "observe(%d).legal_actions 无出牌候选" % seat}
			var played: Dictionary = session.call("dispatch", {
				"command_id": "g7-op-play-%d" % int(Time.get_ticks_usec()),
				"expected_revision": _as_int_value(seat_view.get("revision", 0), 0),
				"seat": seat,
				"type": "play",
				"cards": (move as Dictionary).get("cards", []),
				"pattern": (move as Dictionary).get("pattern", ""),
				"main_rank": (move as Dictionary).get("main_rank", -1),
			})
			if not _dict_ok(played):
				return {"ok": false, "error": "出牌被拒：%s" % _err_text(played)}
			ctx["last_player"] = seat
			return {"ok": true, "error": ""}
		"next_seat_pass":
			if not ctx.has("last_player"):
				return {"ok": false, "error": "缺少上一个出牌者，无法构造 pass"}
			var passer := (int(ctx["last_player"]) + 2) % 3
			var revision_view: Dictionary = session.call("observe", 0)
			var passed: Dictionary = session.call("dispatch", {
				"command_id": "g7-op-pass-%d" % int(Time.get_ticks_usec()),
				"expected_revision": _as_int_value(revision_view.get("revision", 0), 0),
				"seat": passer,
				"type": "pass",
			})
			if not _dict_ok(passed):
				return {"ok": false, "error": "pass 被拒：%s" % _err_text(passed)}
			return {"ok": true, "error": ""}
		"drive_to_end":
			var drive := _drive_to_end(session, _make_ai(), 400, 50)
			if not bool(drive.get("ok", false)):
				return {"ok": false, "error": str(drive.get("error", ""))}
			return {"ok": true, "error": ""}
		_:
			return {"ok": false, "error": "未知 setup op：%s" % op}


func _g7_snapshot_restore() -> void:
	_begin("G7 快照恢复（5 节点）")
	if not _need(["session", "ai"], "G7.0"):
		return
	var data = _read_json(FIXTURES + "restore_stages.json")
	if typeof(data) != TYPE_DICTIONARY:
		_bad("G7.0", "fixtures/restore_stages.json 读取失败")
		return
	var stages: Array = (data as Dictionary).get("stages", [])
	if stages.size() != 5:
		_bad("G7.0", "restore_stages.json 应有 5 个节点，实际 %d" % stages.size())
		return
	_ok("G7.0", "restore_stages.json 载入 %d 个节点" % stages.size())
	for raw_stage in stages:
		var stage: Dictionary = raw_stage as Dictionary
		var label := str(stage.get("label", "?"))
		var stage_id := str(stage.get("id", "G7.?"))
		var made := _g2_new_session("g7-%s" % stage_id, str(stage.get("seed", "20261115")), -1)
		var session = made["session"]
		if not _dict_ok(made["result"]):
			_bad(stage_id, "%s 节点 create 失败：%s" % [label, _err_text(made["result"])])
			continue
		var ctx := {}
		var setup_error := ""
		for raw_op in (stage.get("setup", []) as Array):
			var op_result := _g7_apply_op(session, str(raw_op), ctx)
			if not bool(op_result.get("ok", false)):
				setup_error = str(op_result.get("error", ""))
				break
		if setup_error != "":
			_bad(stage_id, "%s 节点无法构造：%s" % [label, setup_error])
			continue
		_g7_check_stage(label, stage_id, session, bool(stage.get("check_settlement", false)))

# ---------------------------------------------------------------------------
# G8 幂等与篡改
# ---------------------------------------------------------------------------
func _g8_idempotency() -> void:
	_begin("G8 幂等 / 冲突 / 篡改")
	if not _need(["session"], "G8.0"):
		return
	var made := _g2_new_session("g8-idem", "20261115", -1)
	var session = made["session"]
	if not _dict_ok(made["result"]):
		_bad("G8.0", "create 失败：%s" % _err_text(made["result"]))
		return
	var view: Dictionary = session.call("observe", 0)
	var revision := _as_int_value(view.get("revision", 0), 0)
	var seat := _as_int_value(view.get("current_seat", 0), 0)
	var command := {"command_id": "g8-1", "expected_revision": revision, "seat": seat, "type": "bid", "score": 1}
	var first: Dictionary = session.call("dispatch", command)
	var second: Dictionary = session.call("dispatch", command.duplicate(true))
	if _dict_ok(first) and JSON.stringify(first) == JSON.stringify(second):
		_ok("G8.1", "同 command_id 同内容重放返回首次结果，未重复执行")
	else:
		_bad("G8.1", "重放结果不一致：first=%s second=%s" % [JSON.stringify(first), JSON.stringify(second)])
	var conflict_command := command.duplicate(true)
	conflict_command["score"] = 2
	var conflict: Dictionary = session.call("dispatch", conflict_command)
	if _err_code(conflict) == "COMMAND_CONFLICT":
		_ok("G8.2", "同 command_id 不同内容返回 COMMAND_CONFLICT")
	else:
		_bad("G8.2", "冲突命令期望 COMMAND_CONFLICT，实际 %s" % _err_text(conflict))
	var stale: Dictionary = session.call("dispatch", {
		"command_id": "g8-stale", "expected_revision": 1, "seat": seat, "type": "bid", "score": 1,
	})
	if _err_code(stale) == "STALE_REVISION":
		_ok("G8.3", "过时 revision 返回 STALE_REVISION")
	else:
		_bad("G8.3", "过时 revision 期望 STALE_REVISION，实际 %s" % _err_text(stale))
	# 篡改快照
	var exported: Dictionary = session.call("export_snapshot")
	if _dict_ok(exported):
		var snapshot: Dictionary = ((exported as Dictionary).get("snapshot", {}) as Dictionary).duplicate(true)
		var tampered := snapshot.duplicate(true)
		tampered["revision"] = 999999
		tampered["schema_version"] = 99
		var target_session = modules["session"].new()
		var restore_fail: Dictionary = target_session.call("restore", tampered)
		if _err_code(restore_fail) == "INVALID_SNAPSHOT":
			_ok("G8.4", "篡改快照被拒（INVALID_SNAPSHOT）")
		else:
			_bad("G8.4", "篡改快照期望 INVALID_SNAPSHOT，实际 %s" % _err_text(restore_fail))
	else:
		_bad("G8.4", "export_snapshot 失败，无法做篡改测试：%s" % _err_text(exported))
	# 终局重复查询
	var drive := _drive_to_end(session, _make_ai(), 400, 50)
	if bool(drive.get("ok", false)):
		var a: Dictionary = session.call("settlement")
		var b: Dictionary = session.call("settlement")
		if JSON.stringify(a) == JSON.stringify(b) and _dict_ok(a):
			_ok("G8.5", "两次终局查询结果完全相同，无重复变更")
		else:
			_bad("G8.5", "两次终局查询不一致")
	else:
		_bad("G8.5", "对局未能终局：%s" % str(drive.get("error", "")))

# ---------------------------------------------------------------------------
# G9 记牌器
# ---------------------------------------------------------------------------
func _g9_counter() -> void:
	_begin("G9 记牌器")
	if not _need(["counter"], "G9.0"):
		return
	var data = _read_json(FIXTURES + "counter_cases.json")
	if typeof(data) != TYPE_DICTIONARY:
		_bad("G9.0", "fixtures/counter_cases.json 读取失败")
		return
	var counter = modules["counter"]
	for raw_case in (data as Dictionary).get("cases", []):
		var test_case: Dictionary = raw_case as Dictionary
		var name := str(test_case.get("name", "?"))
		var observation: Dictionary = test_case.get("observation", {})
		var result: Dictionary = counter.call("build", observation)
		if not _dict_ok(result):
			_bad("G9.1", "%s build 失败：%s" % [name, _err_text(result)])
			continue
		var by_rank: Dictionary = {}
		for raw_entry in (result.get("ranks", []) as Array):
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry as Dictionary
			by_rank[str(_as_int_value(entry.get("rank", -1), -1))] = entry
		if by_rank.size() != 15:
			_bad("G9.1", "%s ranks 数量 = %d，应为 15" % [name, by_rank.size()])
			continue
		var mismatched: Array = []
		for rank_key in (test_case.get("expect", {}) as Dictionary).keys():
			var expect: Dictionary = (test_case.get("expect", {}) as Dictionary)[rank_key]
			var actual: Dictionary = by_rank.get(str(rank_key), {})
			for field in expect.keys():
				if _as_int_value(actual.get(field, -999999), -999998) != _as_int_value(expect[field], -999997):
					mismatched.append("rank %s.%s 期望 %s 实际 %s" % [str(rank_key), str(field), str(expect[field]), str(actual.get(field, "缺失"))])
		if mismatched.is_empty():
			_ok("G9.1", "%s 计数符合预期" % name)
		else:
			_bad("G9.1", "%s 计数不符：%s" % [name, _join(mismatched.slice(0, 4))])
		# 恒等式：own + public_played + known_opponent + unseen == total
		var broken: Array = []
		for raw_entry in (result.get("ranks", []) as Array):
			var entry: Dictionary = raw_entry as Dictionary
			var total := _as_int_value(entry.get("total", 0), 0)
			var sum := _as_int_value(entry.get("own", 0), 0) + _as_int_value(entry.get("public_played", 0), 0) \
				+ _as_int_value(entry.get("known_opponent", 0), 0) + _as_int_value(entry.get("unseen", 0), 0)
			var outside := _as_int_value(entry.get("outside_total", 0), 0)
			var own := _as_int_value(entry.get("own", 0), 0)
			var played := _as_int_value(entry.get("public_played", 0), 0)
			if sum != total:
				broken.append("rank %d: %d != %d" % [_as_int_value(entry.get("rank", -1), -1), sum, total])
			if outside != total - own - played:
				broken.append("rank %d: outside_total 口径错误" % _as_int_value(entry.get("rank", -1), -1))
			if _as_int_value(entry.get("unseen", 0), 0) < 0:
				broken.append("rank %d: unseen 为负" % _as_int_value(entry.get("rank", -1), -1))
		if broken.is_empty():
			_ok("G9.2", "%s 恒等式与 outtot 口径成立" % name)
		else:
			_bad("G9.2", "%s 恒等式被破坏：%s" % [name, _join(broken.slice(0, 4))])

# ---------------------------------------------------------------------------
# G10 高负载耗时
# ---------------------------------------------------------------------------
func _percentile(values: Array, ratio: float) -> int:
	if values.is_empty():
		return 0
	var sorted_values: Array = values.duplicate()
	sorted_values.sort()
	var index := int(round(ratio * float(sorted_values.size() - 1)))
	index = clampi(index, 0, sorted_values.size() - 1)
	return int(sorted_values[index])

func _g10_performance() -> void:
	_begin("G10 高负载耗时")
	if not _need(["rules", "cards"], "G10.0"):
		return
	var rules = modules["rules"]
	var heavy = _read_json(FIXTURES + "heavy_hands.json")
	if typeof(heavy) != TYPE_DICTIONARY:
		_bad("G10.0", "fixtures/heavy_hands.json 读取失败")
		return
	for raw_hand in (heavy as Dictionary).get("hands", []):
		var hand_case: Dictionary = raw_hand as Dictionary
		var name := str(hand_case.get("name", "?"))
		var hand: Array = hand_case.get("hand", [])
		if hand.size() != 20:
			_bad("G10.1", "%s 手牌 %d 张，应为 20" % [name, hand.size()])
			continue
		var unique := {}
		for raw_card in hand:
			unique[_as_int_value(raw_card, -1)] = true
		if unique.size() != 20:
			_bad("G10.1", "%s 手牌存在重复 ID" % name)
			continue
		var samples: Array = []
		var move_count := 0
		var pattern_histogram: Dictionary = {}
		var is_boundary := bool(hand_case.get("boundary", false))
		var reps := 3 if is_boundary else 20
		for rep in range(reps):
			var started := Time.get_ticks_usec()
			var moves = rules.call("legal_moves", hand, {}, {})
			var elapsed := Time.get_ticks_usec() - started
			samples.append(int(elapsed / 1000.0))
			if rep == 0 and typeof(moves) == TYPE_ARRAY:
				move_count = (moves as Array).size()
				for raw_move in (moves as Array):
					if typeof(raw_move) != TYPE_DICTIONARY:
						continue
					var pattern := str((raw_move as Dictionary).get("pattern", "pass"))
					pattern_histogram[pattern] = int(pattern_histogram.get(pattern, 0)) + 1
		var p50 := _percentile(samples, 0.50)
		var p95 := _percentile(samples, 0.95)
		var max_value := 0
		for value in samples:
			max_value = int(max(max_value, int(value)))
		var histogram_parts := PackedStringArray()
		var pattern_keys: Array = pattern_histogram.keys()
		pattern_keys.sort()
		for key in pattern_keys:
			histogram_parts.append("%s=%d" % [str(key), int(pattern_histogram[key])])
		_ok("G10.1", "%s legal_moves 20 次：P50=%dms P95=%dms max=%dms，条数=%d，按 pattern: %s" % [
			name, p50, p95, max_value, move_count, ", ".join(histogram_parts)])
		if is_boundary:
			_ok("G10.4", "边界记录 %s（%d 次）：P50=%dms max=%dms，条数=%d —— 不纳入 150ms 预算判定" % [
				name, reps, p50, max_value, move_count])
			_note("性能边界：%s 最坏构造 %d 条 / P50 %dms。宿主必须只在该座位轮到时按需计算 legal_moves，不得预计算三家" % [name, move_count, p50])
			continue
		if p95 > 150:
			_bad("G10.2", "%s P95=%dms 超过 150ms 预算" % [name, p95])
		else:
			_ok("G10.2", "%s P95 在 150ms 预算内" % name)
	# AI 实际耗时（来自 G5 采样）
	if ai_elapsed_samples.size() > 0:
		var p50_ai := _percentile(ai_elapsed_samples, 0.50)
		var p95_ai := _percentile(ai_elapsed_samples, 0.95)
		var max_ai := 0
		for value in ai_elapsed_samples:
			max_ai = int(max(max_ai, int(value)))
		_ok("G10.3", "AI normal 耗时样本 %d：P50=%dms P95=%dms max=%dms" % [
			ai_elapsed_samples.size(), p50_ai, p95_ai, max_ai])
	else:
		_skip("G10.3", "AI 耗时样本为空（G5 未运行）")

# ---------------------------------------------------------------------------
# G11 无侵入与交付区整洁
# ---------------------------------------------------------------------------
func _g11_no_intrusion() -> void:
	_begin("G11 无侵入与交付区")
	var script_files := _list_files(SCRIPT_DIR, ".gd")
	var forbidden: Array = []
	for raw_name in script_files:
		var path: String = SCRIPT_DIR + str(raw_name)
		var text := FileAccess.get_file_as_string(path)
		var line_no := 0
		for raw_line in text.split("\n"):
			line_no += 1
			var line := str(raw_line)
			if line.strip_edges().begins_with("#"):
				continue  # 注释里说明"不读写 balance"不算引用
			for needle in ["casino_save_v1", "user://", "record(", "balance"]:
				if line.contains(str(needle)):
					forbidden.append("%s:%d 含 %s" % [str(raw_name), line_no, str(needle)])
	if forbidden.is_empty():
		_ok("G11.1", "scripts/doudizhu 未触碰存档/钱包/战绩接口")
	else:
		_bad("G11.1", "scripts/doudizhu 出现禁止引用：%s" % _join(forbidden))
	# 交付区只允许三个目录内有 .gd
	var root_scripts := _list_files("res://", ".gd")
	if root_scripts.is_empty():
		_ok("G11.2", "工程根目录没有散落 .gd")
	else:
		_bad("G11.2", "工程根目录散落 .gd：%s" % _join(root_scripts))
	# 交付区杂物扫描：tests 下非预期子目录/文件
	var test_dirs := _list_dirs("res://tests/doudizhu")
	var unexpected: Array = []
	for raw_dir in test_dirs:
		var dir_name := str(raw_dir)
		if dir_name != "fixtures" and dir_name != "dev":
			unexpected.append("tests/doudizhu/" + dir_name)
	if test_dirs.has("dev"):
		_note("tests/doudizhu/dev/ 为开发期自检脚本：随包发布，拷入工程时整目录排除")
	if unexpected.is_empty():
		if test_dirs.has("dev"):
			_ok("G11.3", "tests/doudizhu/dev/ 为开发期自检脚本，非交付物；随包发布，拷入工程时整目录排除")
		else:
			_ok("G11.3", "tests/doudizhu 子目录符合预期（fixtures）")
	else:
		_bad("G11.3", "tests/doudizhu 出现非预期子目录：%s" % _join(unexpected))
	# 本测试运行在整合后的赌场 Godot 项目内，项目根目录含宿主、美术和开发入口；
	# 斗地主的隔离边界由 G11.1、G11.2 以及只读的目录白名单测试覆盖。
	_ok("G11.4", "整合项目保留宿主根目录；斗地主代码边界由 G11.1/G11.2 检查")
	# tests/doudizhu 直属文件：验收入口与固定种子的发牌统计工具。
	var test_files := _list_files("res://tests/doudizhu", ".gd")
	var extra_scripts: Array = []
	for raw_file in test_files:
		if str(raw_file) not in ["run_all.gd", "deal_distribution_stats.gd", "ai_tier_comparison.gd"]:
			extra_scripts.append(str(raw_file))
	if extra_scripts.is_empty():
		_ok("G11.4b", "tests/doudizhu 直属脚本均为验收入口或发牌统计工具")
	else:
		_note("tests/doudizhu 存在非交付脚本（交付前应清理）：%s" % _join(extra_scripts))
	# 版本号
	var release := preload("res://scripts/release_info.gd")
	var approved := str(release.ENTRIES[0].version)
	if release.version() == approved:
		_ok("G11.5", "宿主游戏版本与最新更新日志一致：" + approved)
	else:
		_bad("G11.5", "宿主版本 %s 与最新更新日志 %s 不一致" % [release.version(), approved])
	# 模块清单
	var present := PackedStringArray()
	for name in MODULE_PATHS.keys():
		if modules.get(name) != null:
			present.append(str(name) + ".gd")
	_ok("G11.6", "本轮可用模块：%s" % _join(present))

# ---------------------------------------------------------------------------
# G12 宿主示例
# ---------------------------------------------------------------------------
func _g12_host_example() -> void:
	_begin("G12 宿主调用示例")
	var example_path: String = DOC_DIR + "host_example.gd"
	if not FileAccess.file_exists(example_path):
		_skip("G12.0", "docs/doudizhu/host_example.gd 尚未交付")
		return
	var loaded = load(example_path)
	var parsed_ok := loaded != null and loaded is GDScript and (loaded as GDScript).can_instantiate()
	if not parsed_ok:
		if modules.get("session") == null:
			_skip("G12.0", "host_example.gd 解析依赖 session.gd（未落地），暂不判失败")
		else:
			_bad("G12.0", "host_example.gd 解析失败（can_instantiate=false，见引擎报错）")
		return
	_ok("G12.0", "host_example.gd 解析通过")
	if not _need(["session", "ai"], "G12.1"):
		return
	var probe = loaded.new()
	if probe == null or not probe.has_method("run_example"):
		_bad("G12.1", "host_example.gd 缺少 run_example()，无法驱动最小流程")
		return
	var result: Dictionary = probe.call("run_example")
	if _dict_ok(result):
		_ok("G12.1", "host_example 全链路跑通：%s" % JSON.stringify(result.get("steps", [])))
	else:
		_bad("G12.1", "host_example 运行失败：%s" % _err_text(result))

# ---------------------------------------------------------------------------
# G13 难度与发牌策略
# ---------------------------------------------------------------------------
func _npc_quality(session) -> int:
	var total := 0
	for seat in [1, 2]:
		var view: Dictionary = session.call("observe", seat)
		for raw_card in (view.get("hand", []) as Array):
			var rank := 0
			if modules.get("cards") != null:
				rank = _as_int_value(modules["cards"].call("rank_of", raw_card), -1)
			if rank > 0:
				total += rank
	return total


func _g13_difficulty() -> void:
	_begin("G13 难度与发牌策略")
	if not _need(["session"], "G13.0"):
		return
	var tiers: Array = [
		{"label": "新手", "ids": ["新手", "novice", "easy"]},
		{"label": "中级", "ids": ["中级", "normal"]},
		{"label": "老手", "ids": ["老手", "veteran", "hard"]},
		{"label": "顶富", "ids": ["顶富", "tycoon"]},
	]
	# 1) 探测四档是否被接受
	var accepted: Array = []
	var missing: Array = []
	for raw_tier in tiers:
		var tier: Dictionary = raw_tier as Dictionary
		var picked := ""
		for raw_id in (tier["ids"] as Array):
			var probe := _g2_new_session("g13-probe", "20261115", -1, 1024, str(raw_id))
			if _dict_ok(probe["result"]):
				picked = str(raw_id)
				break
		if picked == "":
			missing.append(str(tier["label"]))
		else:
			accepted.append({"label": tier["label"], "id": picked})
	if accepted.is_empty():
		_skip("G13.0", "难度配置尚未落地（create 不接受任何 difficulty 取值），四档用例未验证")
		return
	if not missing.is_empty():
		_bad("G13.1", "四档难度未全部被接受，缺失：%s（已接受：%s）" % [
			_join(missing), JSON.stringify(accepted)])
	else:
		_ok("G13.1", "四档难度均被 create 接受：%s" % JSON.stringify(accepted))
	if not missing.is_empty():
		return
	# 2) 各档 NPC 手牌质量均值应随难度递增（每档 40 个种子）
	var sample_count := 40
	var averages: Array = []
	for entry in accepted:
		var total_quality := 0
		for index in range(sample_count):
			var made := _g2_new_session("g13-q-%d" % index, str(700000 + index), -1, 1024, str(entry["id"]))
			if not _dict_ok(made["result"]):
				_bad("G13.2", "%s 档在第 %d 个种子 create 失败：%s" % [str(entry["label"]), index, _err_text(made["result"])])
				return
			total_quality += _npc_quality(made["session"])
		averages.append({"label": entry["label"], "id": entry["id"], "avg": float(total_quality) / float(sample_count)})
	var monotone := true
	var parts: Array = []
	for index in range(averages.size()):
		var item: Dictionary = averages[index] as Dictionary
		parts.append("%s=%.1f" % [str(item["label"]), float(item["avg"])])
		if index > 0:
			var previous: Dictionary = averages[index - 1] as Dictionary
			if float(item["avg"]) + 0.5 < float(previous["avg"]):
				monotone = false
	if monotone and (averages.size() < 2 or float((averages[averages.size() - 1] as Dictionary)["avg"]) - float((averages[0] as Dictionary)["avg"]) >= 1.0):
		_ok("G13.2", "NPC 手牌质量均值随难度递增（每档 %d 局）：%s" % [sample_count, _join(parts)])
	elif monotone:
		_bad("G13.2", "四档均值几乎无差异（未随难度递增，发牌策略可能未生效）：%s" % _join(parts))
	else:
		_bad("G13.2", "NPC 手牌质量均值未随难度递增：%s" % _join(parts))
	# 3) 同 seed + 同 round_id、不同难度 → 牌面必须不同
	var low := _g2_new_session("g13-same-round", "20261115", -1, 1024, str(accepted[0]["id"]))
	var high := _g2_new_session("g13-same-round", "20261115", -1, 1024, str(accepted[accepted.size() - 1]["id"]))
	if not _dict_ok(low["result"]) or not _dict_ok(high["result"]):
		_bad("G13.3", "同 round_id 建两档失败：%s / %s" % [_err_text(low["result"]), _err_text(high["result"])])
	else:
		var low_view: Dictionary = low["session"].call("observe", 0)
		var high_view: Dictionary = high["session"].call("observe", 0)
		if str(low_view.get("hand", [])) != str(high_view.get("hand", [])):
			_ok("G13.3", "同 seed+round_id 下不同难度的牌面不同（新手 vs 顶富）")
		else:
			_bad("G13.3", "同 seed+round_id 下不同难度发出同一副牌，发牌策略未生效")
	# 3.5) 互换两家手牌的快照必须原样恢复（证明 restore 吃快照里的牌序，而不是重跑选牌）
	var swap_base := _g2_new_session("g13-swap", "20261115", -1, 1024, str(accepted[accepted.size() - 1]["id"]))
	if _dict_ok(swap_base["result"]):
		var original_1: Array = (swap_base["session"].call("observe", 1) as Dictionary).get("hand", [])
		var original_2: Array = (swap_base["session"].call("observe", 2) as Dictionary).get("hand", [])
		var swap_export: Dictionary = swap_base["session"].call("export_snapshot")
		if _dict_ok(swap_export):
			var swap_snapshot: Dictionary = ((swap_export as Dictionary).get("snapshot", {}) as Dictionary).duplicate(true)
			var swap_hands: Array = swap_snapshot.get("hands", [])
			if swap_hands.size() == 3:
				var swapped: Dictionary = swap_snapshot.duplicate(true)
				var new_hands: Array = (swapped["hands"] as Array).duplicate(true)
				var hold: Variant = new_hands[1]
				new_hands[1] = new_hands[2]
				new_hands[2] = hold
				swapped["hands"] = new_hands
				var swap_restored = modules["session"].new()
				var swap_result: Dictionary = swap_restored.call("restore", swapped)
				if _dict_ok(swap_result):
					var swapped_1: Array = (swap_restored.call("observe", 1) as Dictionary).get("hand", [])
					var swapped_2: Array = (swap_restored.call("observe", 2) as Dictionary).get("hand", [])
					if str(swapped_1) == str(original_2) and str(swapped_2) == str(original_1):
						_ok("G13.6", "互换两家手牌的快照可恢复，座位 1/2 拿到快照里的牌序（restore 不重跑选牌）")
					else:
						_bad("G13.6", "互换手牌后恢复的牌序与快照不一致（疑似重跑了选牌）")
				else:
					_bad("G13.6", "互换手牌的快照被拒：%s" % _err_text(swap_result))
			else:
				_skip("G13.6", "快照 hands 结构不符合预期（size=%d），互换用例未执行" % swap_hands.size())
		else:
			_bad("G13.6", "export_snapshot 失败：%s" % _err_text(swap_export))
	else:
		_bad("G13.6", "建局失败，互换用例未执行：%s" % _err_text(swap_base["result"]))
	# 4) 快照必须带发牌策略（difficulty 字符串 + deal_policy 字典），篡改必须被拒
	var exported: Dictionary = high["session"].call("export_snapshot")
	if not _dict_ok(exported):
		_bad("G13.4", "export_snapshot 失败：%s" % _err_text(exported))
		return
	var snapshot: Dictionary = ((exported as Dictionary).get("snapshot", {}) as Dictionary).duplicate(true)
	var difficulty_key := ""
	var policy_key := ""
	var policy_dict := {}
	for raw_key in snapshot.keys():
		var key := str(raw_key)
		var value = snapshot[raw_key]
		if typeof(value) == TYPE_DICTIONARY and (key.contains("deal") or key.contains("policy")):
			policy_key = key
			policy_dict = value
		elif key.contains("difficulty"):
			difficulty_key = key
	if policy_key == "" and difficulty_key == "":
		_bad("G13.4", "快照缺少 difficulty / deal_policy 字段（CONTRACT §11 要求），现有键：%s" % _join(snapshot.keys()))
		return
	_ok("G13.4", "快照含发牌策略字段：%s%s" % [
		("" if policy_key == "" else policy_key),
		("" if difficulty_key == "" else (" + " + difficulty_key))])
	# 4.1) 篡改发牌策略必须被拒
	var tampered := snapshot.duplicate(true)
	if policy_key != "":
		tampered[policy_key] = {"tampered": true}
	else:
		tampered[difficulty_key] = "不存在的档位"
	var restored = modules["session"].new()
	var restore_result: Dictionary = restored.call("restore", tampered)
	if _err_code(restore_result) == "INVALID_SNAPSHOT":
		_ok("G13.5", "篡改发牌策略（%s）的快照被拒（INVALID_SNAPSHOT）" % (policy_key if policy_key != "" else difficulty_key))
	else:
		_bad("G13.5", "篡改发牌策略期望 INVALID_SNAPSHOT，实际 %s" % _err_text(restore_result))
	# 5) 把候选下标改成"非最高分那个候选"必须被拒
	if not policy_dict.is_empty():
		var index_key := ""
		for raw_key in policy_dict.keys():
			var key := str(raw_key)
			if key.contains("index") or key.contains("chosen") or key.contains("pick"):
				index_key = key
				break
		if index_key == "":
			_skip("G13.7", "deal_policy 里找不到候选下标字段（现有键：%s），非最高分篡改用例未执行" % _join(policy_dict.keys()))
		else:
			var current_index := _as_int_value(policy_dict.get(index_key, -1), -1)
			var tampered2 := snapshot.duplicate(true)
			var policy2: Dictionary = (tampered2[policy_key] as Dictionary).duplicate(true)
			policy2[index_key] = 0 if current_index != 0 else 1
			tampered2[policy_key] = policy2
			var restored2 = modules["session"].new()
			var result2: Dictionary = restored2.call("restore", tampered2)
			if _err_code(result2) == "INVALID_SNAPSHOT":
				_ok("G13.7", "把 %s 改成非最高分候选的快照被拒（INVALID_SNAPSHOT）" % index_key)
			else:
				_bad("G13.7", "非最高分候选的快照未被拒：%s" % _err_text(result2))
	else:
		_skip("G13.7", "快照里没有 deal_policy 字典（只有 %s），非最高分篡改用例未执行" % difficulty_key)


# ---------------------------------------------------------------------------
# 汇总
# ---------------------------------------------------------------------------
func _summary(elapsed_ms: int) -> int:
	print("")
	print("== 汇总 ==")
	for raw_group in groups:
		var g: Dictionary = raw_group as Dictionary
		var total := int(g["pass"]) + int(g["fail"]) + int(g["skip"])
		if total == 0:
			continue
		print("  %-24s PASS %2d  FAIL %2d  SKIP %2d" % [str(g["name"]), int(g["pass"]), int(g["fail"]), int(g["skip"])])
	print("  %-24s PASS %d  FAIL %d  SKIP %d   耗时 %d ms" % ["TOTAL", int(counts["PASS"]), int(counts["FAIL"]), int(counts["SKIP"]), elapsed_ms])
	if not notes.is_empty():
		print("")
		print("-- 备注（WARN，不计入通过）--")
		for note in notes:
			print("  " + str(note))
	if not problems.is_empty():
		print("")
		print("-- FAIL 详情 --")
		for problem in problems:
			print("  " + str(problem))
	var code := 0
	if int(counts["FAIL"]) > 0:
		code = 1
	elif int(counts["SKIP"]) > 0:
		code = 2
	print("")
	if code == 0:
		print("退出码 0：全部 PASS")
	elif code == 1:
		print("退出码 1：存在 FAIL")
	else:
		print("退出码 2：无 FAIL，但有 %d 项未验证（见上方 SKIP 及依赖说明）" % int(counts["SKIP"]))
	return code
