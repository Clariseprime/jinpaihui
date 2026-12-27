extends RefCounted
## 斗地主 AI（SPEC §6，INTERNAL_API §4）。
##
## 硬约束：
## - 只吃 observation：不 preload 有状态的 session、不读私有快照、不访问对手手牌，只碰公开键。
## - 同观察 + 同配置 + 同 seed -> 同 action：指纹做 FNV-1a 后喂本地 RNG，从不碰全局 rng。
## - 四档：新手 / 中级 / 老手 / 顶富；easy→新手、normal→中级 保留为别名。
##   hard 无条件等于顶富（老调用不炸）；未知难度回落中级并 push_warning 记一条 WARN。
## - 预算：新手 20ms / 中级 50ms / 老手 80ms / 顶富 150ms（150 即规范硬上限）；到点返回已找到的合法候选。
## - 返回 ok/error/action/reason_code/nodes/elapsed_ms/fallback_used，action 直接取自合法动作。

const TIER_NOVICE := "新手"
const TIER_INTERMEDIATE := "中级"
const TIER_VETERAN := "老手"
const TIER_TOP := "顶富"
const Mind=preload("res://scripts/doudizhu/table_mind.gd")
var mind:Mind

func _init(identity:int=0) -> void:
	mind=Mind.new(identity)

## 各档默认预算（ms）；150 是规范硬上限，不允许超过。
## 口径：预算随难度递增（更聪明的档位拿更多思考时间），但预算不是绑定约束，
## 只有真正做深度搜索（残局规划/对手回应）时才会被用掉。
const TIER_BUDGET_MS := {
	TIER_NOVICE: 10,
	TIER_INTERMEDIATE: 25,
	TIER_VETERAN: 70,
	TIER_TOP: 150,
}
const HARD_CAP_MS := 150
## 主搜索的节点硬上限（确定性预算，替代墙钟截断）。
## 依据：实测约 0.057~0.065 ms/节点，取 1500 → 最坏 ~100ms，留在 SPEC §6 的 150ms 内；
## 换机器/换实现必须重标（用 run_all G10.3 的 AI elapsed max 与 150ms 的距离二分）。
const DEFAULT_MAX_NODES := 1500

## 固定节点仍是日常约束，极端候选量或系统争用时以墙钟限额作保险。
const WALL_CLOCK_LIMIT_USEC := 137000

## 难度别名：中文名为主；easy / normal / hard 保留旧调用，hard 无条件等于顶富。
const DIFFICULTY_ALIASES := {
	"新手": TIER_NOVICE, "novice": TIER_NOVICE, "easy": TIER_NOVICE, "beginner": TIER_NOVICE,
	"中级": TIER_INTERMEDIATE, "intermediate": TIER_INTERMEDIATE, "normal": TIER_INTERMEDIATE,
	"medium": TIER_INTERMEDIATE,
	"老手": TIER_VETERAN, "veteran": TIER_VETERAN, "advanced": TIER_VETERAN,
	"顶富": TIER_TOP, "expert": TIER_TOP, "top": TIER_TOP, "hard": TIER_TOP,
}
## 仅保留给未来新增档位：正常路径不再触发（hard 已是顶富的别名）。
const ERROR_UNSUPPORTED_DIFFICULTY := "UNSUPPORTED_DIFFICULTY"

## 残局搜索只修正手数估值，控牌和队友胜机仍参与排序。
const VETERAN_ENDGAME_MAX_CARDS := 5
const TOP_ENDGAME_MAX_CARDS := 7
## 残局规划的最多展开节点与相对预算（占本档预算的比例）。
const TOP_ENDGAME_MAX_NODES := 96
const TOP_ENDGAME_BUDGET_RATIO := 0.6

# 牌逻辑、rank 常量与连体口径一律走 cards.gd / rules.gd 的公开契约（INTERNAL_API §1/§2），本文件不重复维护。
const Cards := preload("res://scripts/doudizhu/cards.gd")
const Rules := preload("res://scripts/doudizhu/rules.gd")
const Counter := preload("res://scripts/doudizhu/counter.gd")


func choose_action(observation: Dictionary, options: Dictionary) -> Dictionary:
	var started_usec := Time.get_ticks_usec()

	var raw_difficulty := String(options.get("difficulty", TIER_INTERMEDIATE)).strip_edges().to_lower()
	if raw_difficulty == "":
		raw_difficulty = TIER_INTERMEDIATE
	if not DIFFICULTY_ALIASES.has(raw_difficulty):
		# 口径：未知难度回落中级并记一条 WARN（不改变返回结构）。
		push_warning("doudizhu/ai.gd: 未知 difficulty=%s，回落 %s" % [raw_difficulty, TIER_INTERMEDIATE])
	var difficulty := String(DIFFICULTY_ALIASES.get(raw_difficulty, TIER_INTERMEDIATE))

	if observation.is_empty():
		return _failure("INVALID_OBSERVATION", "observation 为空", started_usec, 0, false)

	var phase := String(observation.get("phase", ""))
	var viewer_seat := _as_int(observation.get("viewer_seat", -1), -1)
	var current_seat := _as_int(observation.get("current_seat", -1), -1)

	if viewer_seat < 0 or viewer_seat > 2:
		return _failure("INVALID_SEAT", "viewer_seat 非法：%d" % viewer_seat, started_usec, 0, false)
	if phase == "finished":
		return _failure("INVALID_PHASE", "本局已结束，AI 无动作", started_usec, 0, false)
	if phase == "redeal_pending":
		return _failure("INVALID_PHASE", "等待宿主重新发牌，AI 无动作", started_usec, 0, false)
	if current_seat != viewer_seat:
		return _failure("NOT_YOUR_TURN", "当前座位 %d，不是观察座位 %d" % [current_seat, viewer_seat], started_usec, 0, false)

	var budget_ms := _resolve_budget_ms(options, difficulty)
	var deadline_usec := started_usec + mini(WALL_CLOCK_LIMIT_USEC,budget_ms*1000)
	var max_nodes := _resolve_max_nodes(options)
	var rng := _rng_from(observation, options, difficulty)

	if phase == "bidding":
		return _choose_bid(observation, difficulty, rng, started_usec)
	if phase != "playing":
		return _failure("INVALID_PHASE", "未知 phase：%s" % phase, started_usec, 0, false)

	mind.prepare(observation)
	if observation.get("ruleset_id","") in ["cut_single_v1","cut_double_v1"]:
		return _cut_play(observation,difficulty,rng,started_usec)
	return _choose_play(observation, difficulty, rng, started_usec, deadline_usec, max_nodes)

# Evaluate rank packets using only the actor's hand and public seat counts.
func _cut_strength(hand: Array, two: bool) -> int:
	var counts := _counts_from(hand)
	var value := int(counts[15])*2 + int(counts[14])
	value += int(counts[16])*3 + int(counts[17])*5
	if counts[16]+counts[17] == (4 if two else 2): value += 4
	for rank in range(3,16):
		var n := int(counts[rank])
		if n>=4: value += 5+(n-4)*2
		elif n==3: value += 1
		elif n==1 and rank<11: value -= 1
	if _longest_run(counts,2)>=3: value += 2
	return roundi(value*.48)-4 if two else value-3

func _cut_play(obs: Dictionary, tier: String, rng: RandomNumberGenerator, started: int) -> Dictionary:
	var hand: Array = obs.hand
	var counts := _counts_from(hand)
	var seat := int(obs.viewer_seat)
	var landlord := int(obs.landlord)
	var teammate := _is_teammate(seat,int(obs.target_seat),landlord)
	var lead: bool = obs.target.is_empty()
	var risk := 99
	var friend := -1
	for s in 3:
		if s==seat: continue
		if s!=landlord and seat!=landlord: friend=s
		else: risk=mini(risk,int(obs.hand_sizes[s]))
	var expert := tier in [TIER_VETERAN,TIER_TOP]
	var critical := risk <= (4 if expert else 2)
	var four: bool = obs.ruleset_id == "cut_double_v1"
	var skip:Dictionary={}
	if teammate:
		for action in obs.legal_actions:
			if action.type=="pass":
				skip=action
				break
	var team:=mind.coordinate(obs,obs.legal_actions,skip,counts)
	if not team.is_empty(): return _success(team.move,team.reason,1,started,false)
	var best := {}
	var score_max := -INF
	var seen := {}
	for move in obs.legal_actions:
		if move.type=="pass":
			var hold := 500.0 if teammate else (-300.0 if critical else -42.0)
			if hold>score_max:
				score_max=hold
				best=move
			continue
		var ids: Array = move.cards
		if ids.size()==hand.size(): return _success(move,"go_out",seen.size(),started,false)
		var use := _counts_from(ids)
		var key := str(use)
		if seen.has(key): continue
		seen[key]=true
		var bomb: bool = move.pattern in ["bomb","rocket"]
		# A farmer can finish over a partner, otherwise leave them the lead.
		if teammate and not lead: continue
		var rank := int(move.main_rank)
		var score := 6.0*ids.size()-rank
		score+=mind.preference(move,lead)
		if move.pattern in ["four_two_single","four_two_pair"] and not critical:
			score -= 55.0 if expert else 36.0
		var remaining_groups := 0
		var leftovers := 0
		for r in range(3,18):
			var n := int(counts[r])
			var left := n-int(use[r])
			if left>0:
				remaining_groups+=1
				if left==1: leftovers+=1
			if use[r]==0 or left==0: continue
			if n>=4: score-=145.0 if not critical else 72.0
			elif n>=2: score-=9.0 if expert else 5.0
		if counts[16]+counts[17]==(4 if four else 2) and use[16]+use[17]>0 and move.pattern!="rocket":
			score-=90.0
		if bomb:
			score-=95.0+ids.size()*8+(45 if move.pattern=="rocket" else 0)
			if critical and not lead: score+=98.0
			elif not lead and risk<=6 and remaining_groups<=3: score+=94.0
			if remaining_groups==1: score+=170.0
			if not lead and risk<=8 and obs.target.get("pattern")=="bomb":
				score+=55.0 if expert else 25.0
			if expert and remaining_groups>1 and hand.size()-ids.size()<=12:
				var tail := _remaining_cards(hand,move)
				if not Rules.classify(tail,{"double_deck":four}).is_empty():
					score+=165.0
		elif critical and not lead:
			score+=rank*1.45
		if expert:
			score-=leftovers*1.4
			if lead and risk==ids.size(): score-=24.0
			if lead and friend==(seat+2)%3 and obs.hand_sizes[friend]==ids.size() and ids.size()<=2:
				score+=38.0-rank
			if remaining_groups==1: score+=42.0
		if tier==TIER_TOP and remaining_groups<=4 and not bomb:
			var rest := _remaining_cards(hand,move)
			if not Rules.classify(rest,{"double_deck":four}).is_empty(): score+=120.0
		if tier==TIER_NOVICE: score+=rng.randf_range(-9.0,9.0)
		if score>score_max:
			best=move
			score_max=score
	if best.is_empty(): return _failure("NO_LEGAL_ACTION","没有可用出牌",started,0,false)
	return _success(best.duplicate(true),"cut_tactics",seen.size(),started,false)



## ---------------------------------------------------------------------------
## 叫分
## ---------------------------------------------------------------------------

func _choose_bid(
	observation: Dictionary,
	difficulty: String,
	rng: RandomNumberGenerator,
	started_usec: int
) -> Dictionary:
	var hand := _cards_in(observation.get("hand", []))
	var bids := _int_list(observation.get("bids", []))
	var highest := 0
	for index in range(bids.size()):
		var value := int(bids[index])
		if value > highest:
			highest = value

	var want := 0
	var strength := _bid_strength(hand)
	if observation.get("ruleset_id","") in ["cut_single_v1","cut_double_v1"]:
		strength = _cut_strength(hand,observation.ruleset_id=="cut_double_v1")
	strength+=mind.margin(0)
	if difficulty == TIER_NOVICE:
		strength += rng.randi_range(-3, 4)
	elif difficulty in [TIER_VETERAN, TIER_TOP]:
		var turns := _tricks_needed(_counts_from(hand))
		if observation.get("ruleset_id","")=="cut_double_v1": turns=roundi(turns*.65)
		strength += clampi((7-turns)*2, -6, 6)
		# A rob commits to a higher stake before the bottom cards are visible.
		strength -= highest * (2 if difficulty == TIER_TOP else 1)
		var pressure := clampi(int(observation.get("rob_count",0)),0,3)
		strength -= pressure
		if difficulty == TIER_TOP:
			strength += _structure_margin(hand)
			if pressure>0 and turns>=8: strength-=2
	if difficulty == TIER_NOVICE:
		# 新手更保守：阈值抬高、容易漏叫，强度自然低于中级。
		if strength >= 17:
			want = 3
		elif strength >= 12:
			want = 2
		elif strength >= 8:
			want = 1
	elif strength >= 14:
		want = 3
	elif strength >= 9:
		want = 2
	elif strength >= 5:
		want = 1
	if want <= highest:
		want = 0  # 只能叫比当前更高的分，否则不叫
	if want > 3:
		want = 3

	# Q8 叫分形状（INTERNAL_API 追加裁定）：bidding 阶段只返回 {"type":"bid","score":0..3}
	# （0 = 不叫）；绝不产出 command_id / expected_revision / seat，命令由宿主自己包。
	var allowed_scores := []
	for raw_move in _raw_legal_actions(observation):
		var move: Dictionary = raw_move as Dictionary
		if String(move.get("type", "")) == "bid":
			var option_score := _as_int(move.get("score", -1), -1)
			if option_score >= 0 and option_score <= 3 and not allowed_scores.has(option_score):
				allowed_scores.append(option_score)

	var reason_code := "bid_pass" if want == 0 else "bid_score_%d" % want
	if not allowed_scores.is_empty() and not allowed_scores.has(want):
		# 观察给出的合法叫分里没有目标分数：退到不叫（若允许），否则退到最小合法分
		if allowed_scores.has(0):
			want = 0
		else:
			allowed_scores.sort()
			want = int(allowed_scores[0])
		reason_code = "bid_legal_fallback"

	var action := {"type": "bid", "score": want}
	var result := _success(action, reason_code, 1, started_usec, false)
	var threshold := (12 if highest>0 else 8) if difficulty==TIER_NOVICE else (9 if highest>0 else 5)
	result["uncertainty"]=clampf(1.0-float(absi(strength-threshold))/11.0,0.12,1.0)
	return result


func _bid_strength(hand: Array) -> int:
	var counts := _counts_from(hand)
	var score := 0
	var joker_count := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if not Cards.is_joker_rank(rank):
			continue
		if int(counts[rank]) > 0:
			joker_count += 1
			score += 4
			if rank == Cards.RANK_MAX:
				score += 1  # 大王比小王多 1 分
	score += int(counts[15]) * 2
	score += int(counts[14]) * 1
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX - 1):
		var count := int(counts[rank])
		if count == 4:
			score += 6
		elif count == 3:
			score += 1
	if joker_count >= 2:
		score += 3  # 王炸
	if _longest_run(counts, 1) >= 5:
		score += 2
	if _longest_run(counts, 2) >= 3:
		score += 2
	return score

# Control is worth less when too many isolated low cards need separate leads.
func _structure_margin(hand: Array) -> int:
	var counts := _counts_from(hand)
	var loose := 0
	var triples := 0
	for r in range(3,15):
		loose += int(r<=11 and counts[r]==1)
		triples += int(counts[r]==3)
	var route := maxi(0,_longest_run(counts,1)-4)
	var wings := 2 if _longest_run(counts,3)>=2 else 0
	return clampi(wings+1-maxi(0,loose-route-triples),-4,3)

func choose_doubling(observation: Dictionary, tier: String, multiplier: int, cap: int) -> int:
	var difficulty := String(DIFFICULTY_ALIASES.get(tier, TIER_INTERMEDIATE))
	var hand := _cards_in(observation.get("hand", []))
	var strength := _bid_strength(hand)
	if observation.get("ruleset_id","") in ["cut_single_v1","cut_double_v1"]:
		strength = _cut_strength(hand,observation.ruleset_id=="cut_double_v1")
	var landlord := int(observation.get("landlord",-1))
	var seat := int(observation.get("viewer_seat",-1))
	if difficulty == TIER_NOVICE:
		strength += _rng_from(observation,{"seed":"double"},difficulty).randi_range(-4,5)
	else:
		strength += clampi((8-_tricks_needed(_counts_from(hand)))*2,-6,6)
		if seat == landlord:
			strength -= 3
		elif observation.get("bottom_cards",[]).size()==3:
			for card in observation.bottom_cards:
				if Cards.rank_of(int(card)) >= 15: strength -= 2
		if difficulty in [TIER_VETERAN,TIER_TOP] and seat!=landlord:
			strength += clampi(_bid_strength(hand)-10,-4,4)
		strength -= int(log(float(maxi(1,multiplier)))/log(2.0))*2
	if difficulty == TIER_TOP:
		strength += _structure_margin(hand)
		if seat==landlord and _tricks_needed(_counts_from(hand))>=9: strength-=3
	strength+=mind.margin(1)
	if multiplier>=cap: return 1
	if strength>=23 and multiplier*2<cap: return 4
	return 2 if strength>=14 else 1


## ---------------------------------------------------------------------------
## 出牌
## ---------------------------------------------------------------------------

func _choose_play(
	observation: Dictionary,
	difficulty: String,
	rng: RandomNumberGenerator,
	started_usec: int,
	deadline_usec: int,
	max_nodes: int
) -> Dictionary:
	var hand := _cards_in(observation.get("hand", []))
	if hand.is_empty():
		return _failure("INVALID_OBSERVATION", "hand 为空，无法出牌", started_usec, 0, false)

	var hand_counts := _counts_from(hand)
	var target := _as_move(observation.get("target", {}))
	var is_lead := target.is_empty() or String(target.get("type", "")) == "pass"
	var target_seat := _as_int(observation.get("target_seat", -1), -1)
	var landlord := _as_int(observation.get("landlord", -1), -1)
	var viewer_seat := _as_int(observation.get("viewer_seat", -1), -1)
	var hand_sizes := _int_list(observation.get("hand_sizes", []))
	var teammate := _is_teammate(viewer_seat, target_seat, landlord)
	var threat := _has_opponent_threat(viewer_seat, landlord, hand_sizes, _threat_threshold(difficulty))

	# 候选采集带预算检查点：大牌型的 legal_actions 可能上万条，
	# 归一化阶段不设检查点就会把预算打穿（硬超限 156ms 的真因）。
	var collected := _collect_legal(observation, hand, deadline_usec)
	var plays: Array = collected["plays"]
	var pass_move: Dictionary = collected["pass"]
	var fallback_used := bool(collected["truncated"])

	if is_lead:
		pass_move = {}  # 领出不能不出
		if plays.is_empty():
			return _failure("NO_LEGAL_ACTION", "领出时没有合法出牌候选", started_usec, 0, fallback_used)
	elif plays.is_empty() and not pass_move.is_empty():
		return _success(pass_move.duplicate(true), "only_pass", 0, started_usec, fallback_used)
	elif plays.is_empty():
		return _failure("NO_LEGAL_ACTION", "legal_actions 中没有可执行动作", started_usec, 0, fallback_used)

	var team:=mind.coordinate(observation,plays,pass_move,hand_counts)
	if not team.is_empty(): return _success(team.move,team.reason,1,started_usec,false)
	# Novices share basic table etiquette but do not run the endgame search.
	if difficulty == TIER_NOVICE:
		for move in plays:
			if _card_count_of(move)==hand.size():
				return _success(move,"play_out",1,started_usec,false)
		if teammate and not pass_move.is_empty() and rng.randf()<.72:
			return _success(pass_move,"novice_yield",1,started_usec,false)
		if not pass_move.is_empty() and not teammate and plays.size()<=3 and rng.randf()<0.14:
			return _success(pass_move.duplicate(true),"novice_hesitate",0,started_usec,false)
		return _play_novice(plays, hand_counts, is_lead, rng, started_usec, deadline_usec, fallback_used)

	# 归一化后的检查点：已经超预算就不再进评估，直接交当前最优合法候选。
	if Time.get_ticks_usec() > deadline_usec:
		var safe_move: Dictionary = plays[0] as Dictionary
		return _success(safe_move.duplicate(true), "budget_fallback", 0, started_usec, true)

	# 能一把走完就走完（对队友也一样：那是直接结束比赛，不算无理由压队友）。
	var winning: Array = []
	for raw_move in plays:
		var move: Dictionary = raw_move as Dictionary
		var card_count := _card_count_of(move)
		if card_count == hand.size():
			winning.append(move)
	if not winning.is_empty():
		var chosen_win: Dictionary = winning[0] as Dictionary
		var best_win_rank := _as_int(chosen_win.get("main_rank", 0), 0)
		for raw_move in winning:
			var move: Dictionary = raw_move as Dictionary
			if _as_int(move.get("main_rank", 0), 0) < best_win_rank:
				chosen_win = move
				best_win_rank = _as_int(move.get("main_rank", 0), 0)
		return _success(chosen_win.duplicate(true), "play_out", winning.size(), started_usec, false)

	var advanced := difficulty in [TIER_VETERAN,TIER_TOP]
	var insight := _build_insight(observation)
	var tactics := _table_tactics(observation, hand_sizes)
	var next_seat := (viewer_seat+2)%3
	if difficulty==TIER_TOP and not teammate and hand.size()<=12:
		# A guaranteed two-trick exit outranks even a risky feed to a short partner.
		for move in plays:
			if Time.get_ticks_usec()>=deadline_usec: break
			if _move_unbeatable(move,insight) and not Rules.classify(_remaining_cards(hand,move)).is_empty():
				return _success(move,"forced_two_tricks",1,started_usec,false)
	# Only a matching width can allow an immediate exit, except a rocket or a bomb.
	if advanced and not tactics.is_empty():
		var tactical := _close_table(plays,pass_move,target,teammate,tactics,insight,observation)
		if not tactical.is_empty():
			return _success(tactical.move,tactical.reason,1,started_usec,false)
	# Let a nearly finished partner keep control unless the landlord can escape first.
	if not is_lead and teammate and not pass_move.is_empty():
		var landlord_can_act := landlord==next_seat and int(observation.get("pass_streak",0))==0
		var partner_short := int(tactics.get("partner_size",20))<=3
		var safe_target := _move_unbeatable(target,insight)
		if threat and landlord_can_act and not partner_short and not safe_target and _card_count_of(target)==int(hand_sizes[landlord]):
			var control: Array = []
			for raw_move in plays:
				var move: Dictionary = raw_move as Dictionary
				if move.pattern in ["bomb","rocket"] or (advanced and _move_unbeatable(move,insight)):
					control.append(move)
			if control.is_empty():
				return _success(pass_move.duplicate(true), "pass_teammate", 0, started_usec, false)
			plays = control
		else:
			if difficulty==TIER_TOP and threat and landlord_can_act and not safe_target:
				var interceptions: Array=[]
				for move in _dedupe_plays(plays,deadline_usec):
					if _move_unbeatable(move,insight): interceptions.append({"move":move})
				var rescue:=_endgame_forecast(observation,hand,[{"move":pass_move}]+interceptions,{},rng,deadline_usec)
				if not rescue.is_empty():
					return _success(rescue,"top_team_interception",interceptions.size(),started_usec,false)
			return _success(pass_move.duplicate(true), "pass_teammate", 0, started_usec, false)

	# 对手没快出完时，只为出一手就不惜拆炸/王炸去压牌，不合理：宁可不接。
	if not is_lead and not teammate and not threat and not pass_move.is_empty():
		var all_control := true
		for raw_move in plays:
			var move: Dictionary = raw_move as Dictionary
			var pattern := String(move.get("pattern", ""))
			if pattern != "bomb" and pattern != "rocket":
				all_control = false
				break
		if all_control:
			if advanced and hand.size()<=10:
				for move in plays:
					if _move_unbeatable(move,insight) and not Rules.classify(_remaining_cards(hand,move)).is_empty():
						return _success(move,"control_then_finish",1,started_usec,false)
			return _success(pass_move.duplicate(true), "hold_bomb", 0, started_usec, false)

	var candidates := _dedupe_plays(plays, deadline_usec)
	if candidates.is_empty():
		return _failure("NO_LEGAL_ACTION", "去重后没有候选", started_usec, 0, fallback_used)

	# Passing can preserve a whole chain. Do not spend a control card for a
	# low-value reply if every answer increases the remaining number of leads.
	if advanced and not is_lead and not threat and not teammate and not pass_move.is_empty() and hand.size()>=6:
		var before := _tricks_needed(hand_counts)
		var preserve := true
		for option in candidates:
			if _tricks_needed(_counts_after(hand_counts,option))<=before or _move_unbeatable(option,insight):
				preserve=false
				break
		if preserve: return _success(pass_move,"keep_structure",candidates.size(),started_usec,false)
	var plan_limit := 0
	if difficulty == TIER_VETERAN:
		plan_limit = VETERAN_ENDGAME_MAX_CARDS
	elif difficulty == TIER_TOP:
		plan_limit = TOP_ENDGAME_MAX_CARDS
	var use_plan := plan_limit > 0 and hand.size() <= plan_limit
	var plan_ctx := {
		"nodes": 0,
		"deadline_usec": started_usec + int(float(deadline_usec - started_usec) * TOP_ENDGAME_BUDGET_RATIO),
		"aborted": false,
	}
	var plan_memo := {}

	var scored: Array = []
	var nodes := 0
	for index in range(candidates.size()):
		var now_usec := Time.get_ticks_usec()
		if index > 0 and (now_usec > deadline_usec or nodes >= max_nodes):
			fallback_used = true
			break
		var candidate: Dictionary = candidates[index] as Dictionary
		var counts_after := _counts_after(hand_counts, candidate)
		var score := _score_candidate(
			counts_after, hand_counts, candidate, is_lead, threat, insight, difficulty
		)
		score += _tactical_score(candidate,is_lead,difficulty,tactics,insight)
		score -= mind.preference(candidate,is_lead)
		if difficulty==TIER_TOP and not tactics.is_empty():
			score += _tempo(candidate,counts_after,tactics,insight,is_lead,threat)
		if advanced and _move_unbeatable(candidate,insight) and _tricks_needed(counts_after)==1:
			var remainder:=_remaining_cards(hand,candidate)
			if not Rules.classify(remainder).is_empty(): score-=385.0
		if use_plan and not bool(plan_ctx["aborted"]):
			var remaining := _remaining_cards(hand, candidate)
			var plan_moves := _plan_min_moves(remaining, plan_memo, plan_ctx)
			# 规划只当次级信号：主排序仍用估值，避免"最少手数"压过控牌常识。
			if not plan_ctx.aborted:
				score += float(plan_moves-_tricks_needed(counts_after)) * (86.0 if difficulty==TIER_TOP else 55.0)
		scored.append({"index": index, "score": score, "move": candidate})
		nodes += 1

	if scored.is_empty():
		var first: Dictionary = candidates[0] as Dictionary
		return _success(first.duplicate(true), "only_legal", 0, started_usec, true)

	if scored.size() > 1:
		scored.sort_custom(_sort_scored)

	var chosen: Dictionary = (scored[0] as Dictionary)["move"] as Dictionary
	if difficulty==TIER_TOP:
		var forecast:=_endgame_forecast(observation,hand,scored,pass_move,rng,deadline_usec)
		if not forecast.is_empty():
			return _success(forecast,"top_public_endgame",nodes,started_usec,fallback_used)
	var reason_code := _reason_code(chosen, is_lead, threat, teammate, fallback_used)
	if use_plan and not fallback_used:
		reason_code = "top_endgame_plan" if difficulty==TIER_TOP else "veteran_endgame_plan"
	elif not insight.is_empty() and is_lead and _move_unbeatable(chosen, insight):
		reason_code = "veteran_control_lead"
	var result:=_success(chosen.duplicate(true), reason_code, nodes, started_usec, fallback_used)
	if scored.size()>1:
		result["uncertainty"]=1.0-clampf((float(scored[1].score)-float(scored[0].score))/100.0,0.0,1.0)
	return result

# Estimate who can regain the lead after this move. Only public rank counts
# and seat sizes are available, never the actual distribution of unseen cards.
func _tempo(move: Dictionary, rest: Array, table: Dictionary, insight: Dictionary, lead: bool, danger: bool) -> float:
	if insight.is_empty(): return 0.0
	var width:=_card_count_of(move)
	var rank:=int(move.main_rank)
	var partner:=int(table.partner)
	var control:=_move_unbeatable(move,insight)
	var cost:=0.0
	var high:=int(rest[15])+int(rest[16])+int(rest[17])
	var singles:=0
	for r in range(3,12): singles+=int(rest[r]==1)
	if not danger:
		# Retain a way back in when the residual hand still contains isolated lows.
		cost+=maxi(0,singles-high)*13.0
		if lead and width>=5 and rank<15: cost-=28.0
		if not lead and move.pattern in ["bomb","rocket"]: cost+=128.0
	if width<=2 and move.pattern!="rocket":
		var higher:=int(insight.higher_count[rank]) if width==1 else int(insight.higher_pair[rank])
		for other in table.opponents:
			var left:=int(table.sizes[other])
			if left==width and higher>0:
				cost+=minf(1.0,higher/float(maxi(1,table.sizes[table.next]+table.sizes[(table.next+2)%3])))*280.0
			if left<=3 and control: cost-=40.0
		if partner>=0 and partner==table.next and table.partner_size==2 and width==2 and lead and higher>0:
			cost-=36.0
	return cost

func _close_table(plays: Array, skip: Dictionary, target: Dictionary, teammate: bool, table: Dictionary, insight: Dictionary, obs: Dictionary) -> Dictionary:
	var next := int(table.next)
	var partner := int(table.partner)
	var lead := target.is_empty()
	var next_left := int(table.sizes[next])
	# Feed only the immediate neighbour. If the landlord sits between us,
	# the same low lead can hand them the game.
	if mind.style.is_empty() and lead and partner==next and next_left==1:
		for move in plays:
			if move.pattern=="single" and not _move_unbeatable(move,insight):
				return {"move":move,"reason":"feed_next_single"}
	if next==partner or next_left>3 or next_left<1 or lead: return {}
	if int(obs.get("pass_streak",0))>0: return {}
	var width := _card_count_of(target)
	if teammate and not skip.is_empty() and width!=next_left and next_left==1:
		return {"move":skip,"reason":"protect_partner_lead"}
	if width!=next_left or not target.get("pattern","") in ["single","pair","triple"]: return {}
	# A public bottom card that has not appeared in history is still held by the landlord.
	var known := -1
	if next==table.landlord and next_left==1:
		var bottom: Array=obs.get("bottom_cards",[]).duplicate()
		for entry in obs.get("history",[]):
			if entry.get("seat",-1)==next:
				for id in entry.get("move",{}).get("cards",[]): bottom.erase(id)
		if bottom.size()==1: known=Cards.rank_of(int(bottom[0]))
	if teammate and not skip.is_empty() and ((known<=int(target.main_rank) and known>=0) or _move_unbeatable(target,insight)):
		return {"move":skip,"reason":"partner_already_safe"}
	if teammate and known<0 and table.partner_size<=3 and not skip.is_empty():
		return {"move":skip,"reason":"partner_already_safe"}
	var block: Dictionary={}
	for move in plays:
		if move.pattern in ["rocket","bomb"]:
			if block.is_empty(): block=move
			continue
		# A one-card seat cannot answer with a bomb. Keep the larger joker
		# when a smaller single already covers every remaining rank.
		var covers_single: bool = width==1 and not insight.is_empty() and insight.higher_count[int(move.main_rank)]==0
		if covers_single or (known>=0 and move.main_rank>=known) or _move_unbeatable(move,insight):
			return {"move":move,"reason":"deny_last_trick"}
	if not block.is_empty() and (known>=0 or not teammate or table.partner_size>3):
		return {"move":block,"reason":"cut_exit"}
	return {}

func _table_tactics(observation: Dictionary, sizes: Array) -> Dictionary:
	var seat:=int(observation.get("viewer_seat",-1))
	var landlord:=int(observation.get("landlord",-1))
	if sizes.size()!=3 or seat<0 or landlord<0: return {}
	var partner:=3-seat-landlord if seat!=landlord else -1
	var latest: Dictionary = {}
	var declined := {}
	var previous := {}
	var owner := -1
	var passes := 0
	var support: Array[int]=[0,0,0]
	var history: Array=observation.get("history",[])
	for i in range(maxi(0,history.size()-12),history.size()):
		var entry: Dictionary=history[i]
		var actor:=int(entry.get("seat",-1))
		var move: Dictionary=entry.get("move",{})
		if actor not in [0,1,2]: continue
		if move.get("type")=="pass":
			if not previous.is_empty() and not _is_teammate(actor,owner,landlord):
				declined[actor]=previous
			passes+=1
			if passes>=2: previous={}
		if move.get("type")=="play":
			declined.erase(actor)
			previous=move
			owner=actor
			passes=0
			latest[actor]=move
			if move.get("pattern") in ["bomb","rocket"] or int(move.get("main_rank",0))>=14:
				support[actor]+=1
	return {"next":(seat+2)%3,"partner":partner,"partner_size":int(sizes[partner]) if partner>=0 else 20,
		"opponents":[(seat+2)%3,(seat+1)%3] if seat==landlord else [landlord],
		"landlord":landlord,"sizes":sizes,"latest":latest,"support":support,"declined":declined}

func _tactical_score(move: Dictionary, lead: bool, difficulty: String, table: Dictionary, insight: Dictionary) -> float:
	if table.is_empty(): return 0.0
	var width:=_card_count_of(move)
	var rank:=int(move.get("main_rank",0))
	var control:=_move_unbeatable(move,insight)
	var partner:=int(table.partner)
	var partner_size:=int(table.partner_size)
	var advanced:=difficulty!=TIER_INTERMEDIATE
	var top:=difficulty==TIER_TOP
	var score:=0.0
	for seat in table.opponents:
		var left:=int(table.sizes[seat])
		if left<=0 or left>4: continue
		var urgency:=1.0 if seat==table.next else 0.72
		# Matching a short opponent's whole hand can give them an immediate exit.
		if advanced and width==left and not control and (lead or seat==table.next):
			# Deny an exit to either farmer, even when the other one led.
			score += urgency * (230.0 if left==1 else 108.0)
		if lead and width==left and not control:
			score+=urgency*(155.0 if left==1 else (44.0 if advanced else 25.0))
			score-=urgency*float(rank)*(7.0 if left==1 else 1.5)
			if top and table.latest.get(seat,{}).get("pattern")==move.pattern: score+=12.0
		if control and move.pattern not in ["bomb","rocket"]:
			score-=urgency*(32.0 if advanced else 18.0)
	if lead and partner==table.next and partner_size in [1,2,3] and width==partner_size and not control:
		# A low single gives a one-card partner a route immediately, before the landlord can act.
		var feed:=185.0 if width==1 else (84.0 if advanced else 38.0)
		var observed: Dictionary=table.latest.get(partner,{})
		if advanced and observed.get("pattern")==move.pattern: feed+=34.0
		if top and int(table.support[partner])>0: feed+=15.0
		score-=feed*clampf(1.20-float(rank)/21.0,0.25,1.0)
	if top and lead and partner==table.next and partner_size>=3 and partner_size<=5:
		var last: Dictionary=table.latest.get(partner,{})
		if not control and rank<11 and last.get("pattern","")==move.pattern and width<=partner_size:
			score-=36.0
	if top and lead and not control and rank<11 and width<=2:
		# Prefer leading a suit-independent shape an opponent passed on earlier.
		for other in table.opponents:
			var denied: Dictionary=table.declined.get(other,{})
			if denied.get("pattern","")==move.pattern and int(denied.get("main_rank",18))<=rank:
				score-=21.0
	if advanced and control and lead:
		score+=25.0 if width<=2 else -20.0
	return score

# Explore possible distributions of the public remainder. No live hands enter this search.
func _endgame_forecast(observation: Dictionary, own: Array, scored: Array, pass_move: Dictionary, rng: RandomNumberGenerator, deadline_usec: int) -> Dictionary:
	var sizes: Array=observation.get("hand_sizes",[])
	if sizes.size()!=3 or own.size()>8: return {}
	var seat:=int(observation.viewer_seat)
	var landlord:=int(observation.landlord)
	if landlord<0 or int(sizes[0])+int(sizes[1])+int(sizes[2])>17: return {}
	var unavailable: Dictionary={}
	var declined: Dictionary={}
	var previous_move: Dictionary={}
	var previous_seat:=-1
	var passes:=0
	for card in own: unavailable[card]=true
	for entry in observation.get("history",[]):
		var move: Dictionary=entry.get("move",{})
		var actor:=int(entry.get("seat",-1))
		for card in move.get("cards",[]): unavailable[int(card)]=true
		if move.get("type")=="play":
			declined.erase(actor)
			previous_move=move
			previous_seat=actor
			passes=0
		elif move.get("type")=="pass":
			if not previous_move.is_empty() and not _is_teammate(actor,previous_seat,landlord):
				declined[actor]=previous_move
			passes+=1
			if passes>=2: previous_move={}
	var known: Array=[]
	if seat!=landlord:
		for card in observation.get("bottom_cards",[]):
			if not unavailable.has(int(card)):
				known.append(int(card))
				unavailable[int(card)]=true
	var pool:=Cards.make_deck().filter(func(card): return not unavailable.has(card))
	var first:=(seat+2)%3
	var second:=(seat+1)%3
	var first_count:=int(sizes[first])-(known.size() if first==landlord else 0)
	var second_count:=int(sizes[second])-(known.size() if second==landlord else 0)
	if first_count<0 or second_count<0 or pool.size()!=first_count+second_count: return {}
	var options: Array=[]
	for i in mini(4,scored.size()): options.append(scored[i].move)
	if not pass_move.is_empty(): options.append(pass_move)
	if options.size()<2: return {}
	var utility: Array[float]=[]
	utility.resize(options.size())
	utility.fill(0.0)
	var distinct: Dictionary={}
	var replies: Dictionary={}
	var total_weight:=0.0
	for sample_index in 10:
		if Time.get_ticks_usec()>=deadline_usec: return {}
		for i in range(pool.size()-1,0,-1):
			var j:=rng.randi_range(0,i)
			var swap: Variant=pool[j]
			pool[j]=pool[i]
			pool[i]=swap
		var first_hand:=pool.slice(0,first_count)
		first_hand.sort()
		var signature:=str(first_hand)
		if distinct.has(signature): continue
		distinct[signature]=true
		var hands: Array=[[],[],[]]
		hands[seat]=own
		hands[first]=first_hand
		hands[second]=pool.slice(first_count)
		if seat!=landlord: hands[landlord].append_array(known)
		var weight:=1.0
		for other in [first,second]:
			if not declined.has(other) or hands[other].size()>4: continue
			for reply in Rules.legal_moves(hands[other],declined[other]):
				if reply.get("type")=="play" and reply.cards.size()==hands[other].size():
					weight*=0.22
					break
		total_weight+=weight
		for i in options.size():
			var budget: Array[int]=[45]
			utility[i]+=weight*_forecast_after(hands,seat,landlord,seat,observation.get("target",{}),
				int(observation.get("target_seat",-1)),int(observation.get("pass_streak",0)),options[i],7,budget,replies,deadline_usec)
			if Time.get_ticks_usec()>=deadline_usec: return {}
	var best:=0
	# A likely draw/unknown can still be preferable to a demonstrated loss.
	for i in range(1,options.size()):
		if utility[i]>utility[best]: best=i
	var margin:=maxf(.45,total_weight*.32)
	return options[best].duplicate(true) if utility[best]-utility[0]>margin else {}

func _forecast_after(hands: Array, seat: int, landlord: int, root: int, target: Dictionary, leader: int,
	passes: int, move: Dictionary, depth: int, budget: Array[int], replies: Dictionary, deadline: int) -> float:
	var following:=(seat+2)%3
	if move.type=="play":
		hands=hands.duplicate()
		hands[seat]=_remaining_cards(hands[seat],move)
		if hands[seat].is_empty(): return 1.0 if (seat==landlord)==(root==landlord) else -1.0
		target=move
		leader=seat
		passes=0
	elif passes==1:
		following=leader
		target={}
		passes=0
	else:
		passes+=1
	if depth<=0 or budget[0]<=0 or Time.get_ticks_usec()>=deadline: return 0.0
	budget[0]-=1
	var maximizing:=(following==landlord)==(root==landlord)
	var best:=-1.0 if maximizing else 1.0
	# Physical card IDs matter because replies are removed from the sampled hand.
	var key_state := str(hands[following])+":"+str(target.get("pattern",""))+":"+str(target.get("main_rank",0))+":"+str(target.get("chain_length",1))
	if not replies.has(key_state):
		replies[key_state]=Rules.legal_moves(hands[following],target)
	var moves: Array=replies[key_state]
	var seen: Dictionary={}
	for reply in moves:
		var key:=_rank_signature(reply)
		if seen.has(key): continue
		seen[key]=true
		var value:=_forecast_after(hands,following,landlord,root,target,leader,passes,reply,depth-1,budget,replies,deadline)
		best=maxf(best,value) if maximizing else minf(best,value)
		if (maximizing and best==1.0) or (not maximizing and best==-1.0): break
		if budget[0]<=0: return maxf(best,0.0) if maximizing else minf(best,0.0)
	return best if not seen.is_empty() else 0.0


func _score_candidate(
	counts_after: Array,
	counts_before: Array,
	move: Dictionary,
	is_lead: bool,
	threat: bool,
	insight: Dictionary,
	difficulty: String
) -> float:
	var pattern := String(move.get("pattern", ""))
	var main_rank := _as_int(move.get("main_rank", 0), 0)
	var cards := _cards_in(move.get("cards", []))
	var card_count := cards.size()

	# 主目标：出完后剩下的牌还需要几手才能走完，越少越好。
	var score := float(_tricks_needed(counts_after)) * 100.0

	# 控制牌越早打越亏。
	for raw_card in cards:
		score += _control_weight(Cards.rank_of(int(raw_card))) * 1.5

	# 拆炸/拆王炸的额外代价。
	score += _break_bomb_penalty(counts_before, counts_after, pattern)

	if pattern == "bomb":
		score += 60.0
	elif pattern == "rocket":
		score += 90.0

	if threat:
		if pattern == "bomb" or pattern == "rocket":
			score -= 100.0  # 对手快出完：放炸顶牌
		score -= float(main_rank) * 2.0  # 同类里用更大点数保控制
	elif not is_lead:
		score += float(maxi(0, main_rank - 3)) * 1.0  # 跟牌优先最小能压

	if is_lead:
		score -= float(card_count) * 4.0  # 领出优先甩长牌型/多张

	if _is_hand_empty(counts_after):
		score -= 100000.0
	return score


func _reason_code(
	move: Dictionary,
	is_lead: bool,
	threat: bool,
	teammate: bool,
	fallback_used: bool
) -> String:
	if fallback_used:
		return "budget_fallback"
	var pattern := String(move.get("pattern", ""))
	if pattern == "bomb":
		return "bomb_defense" if threat else "bomb"
	if pattern == "rocket":
		return "rocket"
	if is_lead:
		if _is_chain_move(move):
			return "lead_chain"
		if pattern == "pair":
			return "lead_pair"
		return "lead_low"
	if teammate:
		return "teammate_win"
	if threat:
		return "follow_top"
	return "follow_min"


## 连体牌型不自己列表：pattern 必须属于 rules.PATTERNS，且主体链长 > 1
## （straight / pair_chain / triple_chain / airplane_* 的 chain_length 由 rules.gd 标注）。
func _is_chain_move(move: Dictionary) -> bool:
	var pattern := String(move.get("pattern", ""))
	if not Rules.PATTERNS.has(pattern):
		return false
	return _as_int(move.get("chain_length", 1), 1) > 1


## ---------------------------------------------------------------------------
## 手牌分解估值（公开信息：只用自己的手牌）
## ---------------------------------------------------------------------------

func _tricks_needed(counts: Array) -> int:
	var remaining: Array = counts.duplicate()
	var tricks := 0
	var attach_slots := 0

	# 王炸
	if _joker_presence(remaining) >= 2:
		for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
			if Cards.is_joker_rank(rank) and int(remaining[rank]) > 0:
				remaining[rank] = int(remaining[rank]) - 1
		tricks += 1
	# 炸弹
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX - 1):
		while int(remaining[rank]) >= 4:
			remaining[rank] = int(remaining[rank]) - 4
			tricks += 1

	# 连三（飞机主体）与单三张
	var triple_cursor := Rules.CHAIN_RANK_MIN
	while triple_cursor <= Rules.CHAIN_RANK_MAX:
		if int(remaining[triple_cursor]) >= 3 and int(remaining[triple_cursor + 1]) >= 3:
			var triple_start := triple_cursor
			var triple_length := 1
			while triple_start + triple_length <= Rules.CHAIN_RANK_MAX and int(remaining[triple_start + triple_length]) >= 3:
				triple_length += 1
			for offset in range(0, triple_length):
				var attach_rank := triple_start + offset
				remaining[attach_rank] = int(remaining[attach_rank]) - 3
			tricks += 1
			attach_slots += triple_length
			triple_cursor = triple_start + triple_length
		else:
			triple_cursor += 1
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX - 1):
		while int(remaining[rank]) >= 3:
			remaining[rank] = int(remaining[rank]) - 3
			tricks += 1
			attach_slots += 1

	# 顺子（3..A，至少 5 连）
	var changed := true
	while changed:
		changed = false
		var best_start := -1
		var best_length := 0
		var cursor := Rules.CHAIN_RANK_MIN
		while cursor <= Rules.CHAIN_RANK_MAX:
			if int(remaining[cursor]) >= 1:
				var start := cursor
				var length := 1
				while start + length <= Rules.CHAIN_RANK_MAX and int(remaining[start + length]) >= 1:
					length += 1
				if length >= 5 and length <= Rules.MAX_CHAIN_LEN and length > best_length:
					best_length = length
					best_start = start
				cursor = start + length
			else:
				cursor += 1
		if best_start >= 0:
			for offset in range(0, best_length):
				var target_rank := best_start + offset
				remaining[target_rank] = int(remaining[target_rank]) - 1
			tricks += 1
			changed = true

	# 连对（3..A，至少 3 连对）
	changed = true
	while changed:
		changed = false
		var best_start := -1
		var best_length := 0
		var cursor := Rules.CHAIN_RANK_MIN
		while cursor <= Rules.CHAIN_RANK_MAX:
			if int(remaining[cursor]) >= 2:
				var start := cursor
				var length := 1
				while start + length <= Rules.CHAIN_RANK_MAX and int(remaining[start + length]) >= 2:
					length += 1
				if length >= 3 and length <= Rules.MAX_CHAIN_LEN and length > best_length:
					best_length = length
					best_start = start
				cursor = start + length
			else:
				cursor += 1
		if best_start >= 0:
			for offset in range(0, best_length):
				var target_rank := best_start + offset
				remaining[target_rank] = int(remaining[target_rank]) - 2
			tricks += 1
			changed = true

	# 剩余对子与单张
	var singles := 0
	var pairs := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		var count := int(remaining[rank])
		while count >= 2:
			pairs += 1
			count -= 2
		singles += count

	# 三带附件：优先用单张，其次拆对子
	while attach_slots > 0 and singles > 0:
		attach_slots -= 1
		singles -= 1
	while attach_slots > 0 and pairs > 0:
		attach_slots -= 1
		pairs -= 1
	return tricks + singles + pairs


func _control_weight(rank: int) -> float:
	if Cards.is_joker_rank(rank):
		return 14.0 if rank == Cards.RANK_MAX else 12.0
	if rank == 15:
		return 9.0
	if rank == 14:
		return 5.0
	if rank >= 11:
		return 2.0
	return 0.5


func _break_bomb_penalty(counts_before: Array, counts_after: Array, pattern: String) -> float:
	var penalty := 0.0
	if pattern != "bomb":
		for rank in range(Cards.RANK_MIN, Cards.RANK_MAX - 1):
			if int(counts_before[rank]) >= 4 and int(counts_after[rank]) < int(counts_before[rank]):
				penalty += 45.0
	if pattern != "rocket":
		if _joker_presence(counts_before) >= 2 and _joker_presence(counts_after) < 2:
			penalty += 45.0
	return penalty


## 手里还有几个王（王各 1 张，所以"有王"的 rank 数就是王数）。
func _joker_presence(counts: Array) -> int:
	var present := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if Cards.is_joker_rank(rank) and int(counts[rank]) > 0:
			present += 1
	return present


func _is_hand_empty(counts: Array) -> bool:
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if int(counts[rank]) > 0:
			return false
	return true


## ---------------------------------------------------------------------------
## 观察读取（只碰公开键）
## ---------------------------------------------------------------------------

func _read_legal_actions(observation: Dictionary, hand: Array) -> Array:
	var hand_ids := {}
	for raw_card in hand:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		hand_ids[card_id] = int(hand_ids.get(card_id, 0)) + 1

	var result: Array = []
	for raw_move in _raw_legal_actions(observation):
		var move := _normalize_move(raw_move, hand_ids)
		if not move.is_empty():
			result.append(move)
	return result


func _normalize_move(raw_move: Variant, hand_ids: Dictionary) -> Dictionary:
	if typeof(raw_move) != TYPE_DICTIONARY:
		return {}
	var source: Dictionary = raw_move as Dictionary
	var move_type := String(source.get("type", ""))
	if move_type == "pass":
		return {"type": "pass", "cards": []}
	if move_type != "play":
		return {}

	var cards_value: Variant = source.get("cards", [])
	if typeof(cards_value) != TYPE_ARRAY:
		return {}
	var raw_cards: Array = cards_value as Array
	var cards: Array = []
	var used := {}
	for raw_card in raw_cards:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			return {}
		if not hand_ids.has(card_id):
			return {}
		used[card_id] = int(used.get(card_id, 0)) + 1
		if int(used[card_id]) > int(hand_ids[card_id]):
			return {}
		cards.append(card_id)
	if cards.is_empty() or cards.size() != raw_cards.size():
		return {}

	cards.sort()
	var pattern := String(source.get("pattern", ""))
	if pattern == "":
		return {}
	var main_rank := _as_int(source.get("main_rank", -1), -1)
	if main_rank < 0:
		return {}
	var chain_length := _as_int(source.get("chain_length", 1), 1)
	if chain_length < 1:
		chain_length = 1
	return {
		"type": "play",
		"cards": cards,
		"pattern": pattern,
		"main_rank": main_rank,
		"chain_length": chain_length,
		"card_count": cards.size(),
	}


func _raw_legal_actions(observation: Dictionary) -> Array:
	var value: Variant = observation.get("legal_actions", [])
	if typeof(value) != TYPE_ARRAY:
		return []
	var source: Array = value as Array
	var result: Array = []
	for raw_move in source:
		if typeof(raw_move) == TYPE_DICTIONARY:
			result.append(raw_move)
	return result


func _as_move(raw_move: Variant) -> Dictionary:
	if typeof(raw_move) != TYPE_DICTIONARY:
		return {}
	return (raw_move as Dictionary).duplicate(true)


func _cards_in(raw_value: Variant) -> Array:
	if typeof(raw_value) != TYPE_ARRAY:
		return []
	var source: Array = raw_value as Array
	var cards: Array = []
	for raw_card in source:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		cards.append(card_id)
	return cards


func _int_list(raw_value: Variant) -> Array:
	if typeof(raw_value) != TYPE_ARRAY:
		return []
	var source: Array = raw_value as Array
	var result: Array = []
	for raw_item in source:
		result.append(_as_int(raw_item, -1))
	return result


func _counts_from(hand: Array) -> Array:
	var counts: Array = []
	# 槽位数 = rank 域大小（0..RANK_MAX），由 Cards 契约常量推导，不写死数字。
	counts.resize(Cards.RANK_MAX + 1)
	for index in range(0, Cards.RANK_MAX + 1):
		counts[index] = 0
	for raw_card in hand:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		var rank := Cards.rank_of(card_id)
		if rank < 0:
			continue
		counts[rank] = int(counts[rank]) + 1
	return counts


func _counts_after(counts_before: Array, move: Dictionary) -> Array:
	var counts: Array = counts_before.duplicate()
	for raw_card in _cards_in(move.get("cards", [])):
		var rank := Cards.rank_of(int(raw_card))
		if rank < 0:
			continue
		if int(counts[rank]) > 0:
			counts[rank] = int(counts[rank]) - 1
	return counts


func _card_count_of(move: Dictionary) -> int:
	var declared := _as_int(move.get("card_count", -1), -1)
	if declared >= 0:
		return declared
	return _cards_in(move.get("cards", [])).size()


func _dedupe_plays(plays: Array, deadline_usec: int) -> Array:
	# 同牌型、同主点数、同张数、同点数构成的动作估值完全一样，只留物理代表。
	var seen := {}
	var result: Array = []
	for index in range(plays.size()):
		# 去重阶段也带检查点（26k 候选的手牌会在这里把预算打穿）。
		if index > 0 and index % 64 == 0 and Time.get_ticks_usec() > deadline_usec:
			break
		var move: Dictionary = plays[index] as Dictionary
		var key := String(move.get("pattern", "")) + "|" \
			+ str(_as_int(move.get("main_rank", 0), 0)) + "|" \
			+ str(_card_count_of(move)) + "|" + _rank_signature(move)
		if seen.has(key):
			continue
		seen[key] = true
		result.append(move)
	return result


## ---------------------------------------------------------------------------
## 候选采集（带预算检查点）
## ---------------------------------------------------------------------------

## 把 observation.legal_actions 归一化成可评分候选；归一化阶段按预算截断并置 fallback。
func _collect_legal(observation: Dictionary, hand: Array, deadline_usec: int) -> Dictionary:
	var hand_ids := {}
	for raw_card in hand:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		hand_ids[card_id] = int(hand_ids.get(card_id, 0)) + 1
	var raw_actions := _raw_legal_actions(observation)
	var plays: Array = []
	var pass_move: Dictionary = {}
	var truncated := false
	for index in range(raw_actions.size()):
		if index > 0 and index % 32 == 0 and Time.get_ticks_usec() > deadline_usec:
			truncated = true
			break
		var move := _normalize_move(raw_actions[index], hand_ids)
		if move.is_empty():
			continue
		if String(move.get("type", "")) == "pass":
			pass_move = move
		else:
			plays.append(move)
	return {"plays": plays, "pass": pass_move, "truncated": truncated}


## ---------------------------------------------------------------------------
## 新手档：只保证合法且不太蠢
## ---------------------------------------------------------------------------

func _play_novice(
	plays: Array,
	hand_counts: Array,
	is_lead: bool,
	rng: RandomNumberGenerator,
	started_usec: int,
	deadline_usec: int,
	fallback_used: bool
) -> Dictionary:
	var hand_total := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		hand_total += int(hand_counts[rank])
	var best: Dictionary = {}
	var best_score := 0.0
	var nodes := 0
	for index in range(plays.size()):
		if index > 0 and index % 32 == 0 and Time.get_ticks_usec() > deadline_usec:
			fallback_used = true
			break
		var move: Dictionary = plays[index] as Dictionary
		nodes += 1
		if _card_count_of(move) >= hand_total:
			return _success(move.duplicate(true),"play_out",nodes,started_usec,false)
		var score := _novice_score(move, hand_counts)
		score-=mind.preference(move,is_lead)*3.
		if best.is_empty() or score < best_score:
			best = move
			best_score = score
		elif is_equal_approx(score, best_score):
			# 同分用 seed 派生的本地 rng 定胜负，确定性不变
			if rng.randi_range(0, 1) == 0:
				best = move
	if best.is_empty():
		# 只剩"一把走完"这一条合法路时才走
		var forced: Dictionary = plays[0] as Dictionary
		return _success(
			forced.duplicate(true),
			("novice_lead" if is_lead else "novice_follow"),
			nodes, started_usec, true
		)
	return _success(
		best.duplicate(true),
		("novice_lead" if is_lead else "novice_follow"),
		nodes, started_usec, fallback_used
	)


## 新手偏爱单牌，偶尔过早用炸；当前能走完时直接走完。
func _novice_score(move: Dictionary, hand_counts: Array) -> float:
	var pattern := String(move.get("pattern", ""))
	var main_rank := _as_int(move.get("main_rank", 0), 0)
	var card_count := _card_count_of(move)
	var score := float(main_rank) * 10.0
	if pattern == "bomb":
		score -= 145.0
	elif pattern == "rocket":
		score -= 120.0
	if card_count >= 2:
		score += 120.0  # 更爱出单张，会拆对子/顺子
	return score


## ---------------------------------------------------------------------------
## 老手 / 顶富：公开信息记牌器洞察
## ---------------------------------------------------------------------------

## 只用 counter.gd 的公开信息结果，不碰任何隐藏牌。
func _build_insight(observation: Dictionary) -> Dictionary:
	var counter := Counter.build(observation)
	if not bool(counter.get("ok", false)):
		return {}
	var rows_value: Variant = counter.get("ranks", [])
	if typeof(rows_value) != TYPE_ARRAY:
		return {}
	var unseen: Array = []
	unseen.resize(Cards.RANK_MAX + 1)
	for rank in range(0, Cards.RANK_MAX + 1):
		unseen[rank] = 0
	for raw_row in (rows_value as Array):
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row as Dictionary
		var rank := _as_int(row.get("rank", -1), -1)
		if rank < 0 or rank > Cards.RANK_MAX:
			continue
		unseen[rank] = _as_int(row.get("outside_total", 0), 0)
	# higher_count[r]：未见且点数比 r 大的总张数；higher_pair[r]：其中能成对的点数个数
	var higher_count: Array = []
	var higher_pair: Array = []
	higher_count.resize(Cards.RANK_MAX + 1)
	higher_pair.resize(Cards.RANK_MAX + 1)
	var running := 0
	var pair_ranks := 0
	for rank in range(Cards.RANK_MAX, -1, -1):
		higher_count[rank] = running
		higher_pair[rank] = pair_ranks
		running += int(unseen[rank])
		if int(unseen[rank]) >= 2:
			pair_ranks += 1
	var bomb_like := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX - 1):
		if int(unseen[rank]) >= int(Cards.SUITS_PER_RANK):
			bomb_like += 1
	var joker_unseen := 0
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if Cards.is_joker_rank(rank) and int(unseen[rank]) > 0:
			joker_unseen += 1
	return {
		"unseen": unseen,
		"higher_count": higher_count,
		"higher_pair": higher_pair,
		"bomb_like": bomb_like,
		"rocket_unseen": joker_unseen >= 2,
	}


## 这手牌在对手手里"接不住"吗（只看未见公开信息；炸弹/王炸能接就不算）。
func _move_unbeatable(move: Dictionary, insight: Dictionary) -> bool:
	if insight.is_empty():
		return false
	var pattern := String(move.get("pattern", ""))
	var main_rank := _as_int(move.get("main_rank", 0), 0)
	var higher_count: Array = insight["higher_count"]
	var higher_pair: Array = insight["higher_pair"]
	if main_rank < 0 or main_rank > higher_count.size() - 1:
		return false
	var bomb_like := int(insight["bomb_like"])
	var rocket_unseen := bool(insight["rocket_unseen"])
	if pattern == "single":
		return int(higher_count[main_rank]) == 0 and bomb_like == 0 and not rocket_unseen
	if pattern == "pair":
		return int(higher_pair[main_rank]) == 0 and bomb_like == 0 and not rocket_unseen
	if pattern == "rocket": return true
	if pattern=="bomb":
		if rocket_unseen: return false
		for rank in range(main_rank+1,16):
			if int(insight.unseen[rank])>=4: return false
		return true
	if pattern in ["triple","triple_single","triple_pair"]:
		if bomb_like>0 or rocket_unseen: return false
		for rank in range(main_rank+1,16):
			if int(insight.unseen[rank])>=3: return false
		return true
	return false


## ---------------------------------------------------------------------------
## 顶富：残局最优规划（只规划自己的手牌，不假设对手牌）
## ---------------------------------------------------------------------------

func _remaining_cards(cards: Array, move: Dictionary) -> Array:
	var remove := {}
	for raw_card in _cards_in(move.get("cards", [])):
		var card_id := int(raw_card)
		remove[card_id] = int(remove.get(card_id, 0)) + 1
	var rest: Array = []
	for raw_card in cards:
		var card_id := _as_card_id(raw_card)
		if card_id < 0:
			continue
		if int(remove.get(card_id, 0)) > 0:
			remove[card_id] = int(remove[card_id]) - 1
		else:
			rest.append(card_id)
	return rest


func _rank_multiset_key(cards: Array) -> String:
	var counts := _counts_from(cards)
	var parts: PackedStringArray = PackedStringArray()
	for rank in range(Cards.RANK_MIN, Cards.RANK_MAX + 1):
		if int(counts[rank]) > 0:
			parts.append("%d:%d" % [rank, int(counts[rank])])
	return ";".join(parts)


## 把这些牌打完最少还要几手（自己最优规划，memo 化，带节点/时间预算）。
func _plan_min_moves(cards: Array, memo: Dictionary, ctx: Dictionary) -> int:
	if cards.is_empty():
		return 0
	var key := _rank_multiset_key(cards)
	if memo.has(key): return int(memo[key])
	var fallback := _tricks_needed(_counts_from(cards))
	if bool(ctx["aborted"]):
		return fallback
	if int(ctx["nodes"]) >= TOP_ENDGAME_MAX_NODES or Time.get_ticks_usec() > int(ctx["deadline_usec"]):
		ctx["aborted"] = true
		return fallback
	ctx["nodes"] = int(ctx["nodes"]) + 1
	var moves := Rules.legal_moves(cards, {})
	var seen := {}
	var best := 999
	for raw_move in moves:
		if typeof(raw_move) != TYPE_DICTIONARY:
			continue
		var move: Dictionary = raw_move as Dictionary
		if String(move.get("type", "")) != "play":
			continue
		# Any partition contains one trick using the first card. Explore that trick first.
		if not move.cards.has(cards[0]): continue
		var dedupe_key := _rank_signature(move)
		if seen.has(dedupe_key):
			continue
		seen[dedupe_key] = true
		var sub := 1 + _plan_min_moves(_remaining_cards(cards, move), memo, ctx)
		if sub < best:
			best = sub
		if bool(ctx["aborted"]):
			break
	if bool(ctx["aborted"]) or best >= 999:
		return fallback
	memo[key] = best
	return best


func _rank_signature(move: Dictionary) -> String:
	var ranks: Array = []
	for raw_card in _cards_in(move.get("cards", [])):
		var rank := Cards.rank_of(int(raw_card))
		if rank >= 0:
			ranks.append(rank)
	ranks.sort()
	var parts: PackedStringArray = PackedStringArray()
	for rank in ranks:
		parts.append(str(rank))
	return ",".join(parts)


func _sort_scored(a: Variant, b: Variant) -> bool:
	var left: Dictionary = a as Dictionary
	var right: Dictionary = b as Dictionary
	var left_score := float(left.get("score", 0.0))
	var right_score := float(right.get("score", 0.0))
	if is_equal_approx(left_score, right_score):
		return int(left.get("index", 0)) < int(right.get("index", 0))
	return left_score < right_score


## ---------------------------------------------------------------------------
## 公开信息推断
## ---------------------------------------------------------------------------

func _is_teammate(viewer_seat: int, other_seat: int, landlord: int) -> bool:
	if viewer_seat < 0 or other_seat < 0 or other_seat > 2 or landlord < 0:
		return false
	if viewer_seat == other_seat:
		return false
	return viewer_seat != landlord and other_seat != landlord


## 对手"快出完"的判定门槛：新手不做这套，其余档统一 2 张。
func _threat_threshold(difficulty: String) -> int:
	if difficulty == TIER_NOVICE:
		return 0
	return 2


func _has_opponent_threat(viewer_seat: int, landlord: int, hand_sizes: Array, threshold: int) -> bool:
	if viewer_seat < 0 or landlord < 0 or threshold <= 0:
		return false
	for seat in range(0, 3):
		if seat == viewer_seat:
			continue
		var is_opponent := (viewer_seat == landlord) or (seat == landlord)
		if not is_opponent:
			continue
		if seat >= hand_sizes.size():
			continue
		var size := int(hand_sizes[seat])
		if size >= 1 and size <= threshold:
			return true
	return false


func _longest_run(counts: Array, min_count: int) -> int:
	var best := 0
	var cursor := Rules.CHAIN_RANK_MIN
	while cursor <= Rules.CHAIN_RANK_MAX:
		if int(counts[cursor]) >= min_count:
			var start := cursor
			var length := 1
			while start + length <= Rules.CHAIN_RANK_MAX and int(counts[start + length]) >= min_count:
				length += 1
			if length > best and length <= Rules.MAX_CHAIN_LEN:
				best = length
			cursor = start + length
		else:
			cursor += 1
	return best


## ---------------------------------------------------------------------------
## 确定性随机与配置
## ---------------------------------------------------------------------------

func _resolve_budget_ms(options: Dictionary, difficulty: String) -> int:
	var default_ms := int(TIER_BUDGET_MS.get(difficulty, int(TIER_BUDGET_MS[TIER_INTERMEDIATE])))
	var budget_ms := _as_int(options.get("budget_ms", default_ms), default_ms)
	if budget_ms <= 0:
		budget_ms = default_ms
	if budget_ms > HARD_CAP_MS:
		budget_ms = HARD_CAP_MS
	return budget_ms


func _resolve_max_nodes(options: Dictionary) -> int:
	var max_nodes := _as_int(options.get("max_nodes", DEFAULT_MAX_NODES), DEFAULT_MAX_NODES)
	if max_nodes <= 0:
		max_nodes = DEFAULT_MAX_NODES
	return max_nodes


func _rng_from(observation: Dictionary, options: Dictionary, difficulty: String) -> RandomNumberGenerator:
	var seed_text := String(options.get("seed", "0"))
	var hashed := _fnv1a32(seed_text + "\n" + difficulty + "\n" + _fingerprint(observation))
	var rng := RandomNumberGenerator.new()
	rng.seed = hashed
	return rng


func _fnv1a32(text: String) -> int:
	var hash_value := 2166136261
	for index in range(0, text.length()):
		hash_value = hash_value ^ text.unicode_at(index)
		hash_value = (hash_value * 16777619) & 0xFFFFFFFF
	return hash_value


## 只由公开字段生成的稳定指纹；观察里多出任何未知键都不影响。
func _fingerprint(observation: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("rid=" + String(observation.get("round_id", "")))
	parts.append("phase=" + String(observation.get("phase", "")))
	parts.append("seat=" + str(_as_int(observation.get("viewer_seat", -1), -1)))
	parts.append("hand=" + _sorted_cards_key(observation.get("hand", [])))
	parts.append("sizes=" + _int_list_key(observation.get("hand_sizes", [])))
	parts.append("landlord=" + str(_as_int(observation.get("landlord", -1), -1)))
	parts.append("bottom=" + _sorted_cards_key(observation.get("bottom_cards", [])))
	parts.append("bids=" + _int_list_key(observation.get("bids", [])))
	parts.append("current=" + str(_as_int(observation.get("current_seat", -1), -1)))
	parts.append("target=" + _move_key(observation.get("target", {})))
	parts.append("target_seat=" + str(_as_int(observation.get("target_seat", -1), -1)))
	parts.append("pass_streak=" + str(_as_int(observation.get("pass_streak", 0), 0)))
	parts.append("plays=" + _int_list_key(observation.get("plays_count", [])))
	parts.append("mul=" + str(_as_int(observation.get("multiplier", 1), 1)))
	parts.append("history=" + _history_key(observation.get("history", [])))
	parts.append("legal=" + _legal_key(observation.get("legal_actions", [])))
	return "\n".join(parts)


func _sorted_cards_key(raw_value: Variant) -> String:
	var cards := _cards_in(raw_value)
	cards.sort()
	var parts: PackedStringArray = PackedStringArray()
	for card_id in cards:
		parts.append(str(card_id))
	return ",".join(parts)


func _int_list_key(raw_value: Variant) -> String:
	var values := _int_list(raw_value)
	var parts: PackedStringArray = PackedStringArray()
	for value in values:
		parts.append(str(value))
	return ",".join(parts)


func _move_key(raw_move: Variant) -> String:
	if typeof(raw_move) != TYPE_DICTIONARY:
		return "-"
	var move: Dictionary = raw_move as Dictionary
	if move.is_empty():
		return "-"
	var parts: PackedStringArray = PackedStringArray()
	parts.append(String(move.get("type", "")))
	parts.append(_sorted_cards_key(move.get("cards", [])))
	parts.append(String(move.get("pattern", "")))
	parts.append(str(_as_int(move.get("main_rank", 0), 0)))
	parts.append(str(_as_int(move.get("chain_length", 1), 1)))
	parts.append(str(_as_int(move.get("card_count", 0), 0)))
	return "|".join(parts)


func _history_key(raw_value: Variant) -> String:
	if typeof(raw_value) != TYPE_ARRAY:
		return ""
	var entries: Array = raw_value as Array
	var parts: PackedStringArray = PackedStringArray()
	for raw_entry in entries:
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = raw_entry as Dictionary
		parts.append(str(_as_int(entry.get("seq", -1), -1)) + "@" \
			+ str(_as_int(entry.get("seat", -1), -1)) + ":" + _move_key(entry.get("move", {})))
	return "/".join(parts)


func _legal_key(raw_value: Variant) -> String:
	if typeof(raw_value) != TYPE_ARRAY:
		return ""
	var entries: Array = raw_value as Array
	var parts: PackedStringArray = PackedStringArray()
	# 指纹只需要稳定：超大候选表（上万条）只取前 256 条，避免在指纹上花预算。
	var limit := mini(entries.size(), 256)
	for index in range(limit):
		parts.append(_move_key(entries[index]))
	return "/".join(parts)


## ---------------------------------------------------------------------------
## 基础工具
## ---------------------------------------------------------------------------

## JSON 往返容错（int / 整值 float）→ 合法 card_id；牌合法性判定交给 cards.gd。
func _as_card_id(raw_card: Variant) -> int:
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


func _as_int(raw_value: Variant, fallback: int) -> int:
	if typeof(raw_value) == TYPE_INT:
		return int(raw_value)
	if typeof(raw_value) == TYPE_FLOAT:
		var value := float(raw_value)
		if value == floor(value):
			return int(value)
	return fallback


func _elapsed_ms(started_usec: int) -> int:
	var elapsed := Time.get_ticks_usec() - started_usec
	if elapsed < 0:
		elapsed = 0
	return int(float(elapsed) / 1000.0)


func _success(
	action: Dictionary,
	reason_code: String,
	nodes: int,
	started_usec: int,
	fallback_used: bool
) -> Dictionary:
	return {
		"ok": true,
		"error": null,
		"action": action,
		"reason_code": reason_code,
		"nodes": nodes,
		"elapsed_ms": _elapsed_ms(started_usec),
		"fallback_used": fallback_used,
	}


func _failure(
	code: String,
	message: String,
	started_usec: int,
	nodes: int,
	fallback_used: bool
) -> Dictionary:
	return {
		"ok": false,
		"error": {"code": code, "message": message},
		"action": {},
		"reason_code": "error_" + code.to_lower(),
		"nodes": nodes,
		"elapsed_ms": _elapsed_ms(started_usec),
		"fallback_used": fallback_used,
	}
