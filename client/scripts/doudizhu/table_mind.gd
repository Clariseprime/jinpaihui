extends RefCounted
# Only public information and the acting seat's cards enter these decisions.
const Cards=preload("res://scripts/doudizhu/cards.gd")
# Avatar id (negative = -(player slot+1) for auto only).
# bid margin, doubling margin, pace offset, pressure, bomb appetite, favourite lead.
const STYLES={
	1:[-1,-1,.06,.32,-.65,"pair"], # 宋晚棠 留后手
	2:[1,0,-.07,.78,.28,"single"], # 洛川 单张抢权
	3:[1,1,-.10,.52,.12,"straight"], # 林知月 先清长顺
	4:[-2,-2,.15,.24,-.90,"triple"], # 周伯言 算尾牌
	5:[0,1,-.04,.47,.40,"pair_chain"], # 苏曼青 连对
	6:[2,2,-.13,.95,.95,"bomb"], # 顾辰 主动争控
	7:[1,0,.015,.87,.55,"triple_chain"], # 沈知夏 飞机
	9:[-1,0,.09,.43,-.38,"triple"], # 乔安娜 三带
	11:[-1,-2,.04,.19,-.84,"straight"], # 艾琳 整手出顺
	13:[2,1,-.11,.82,.77,"pair_chain"], # 娜迪娅 强压连对
	15:[-2,-1,.13,.12,-1.,"pair"], # 许静宜 省大牌
	17:[0,-1,.08,.59,-.43,"single"], # 唐若兰 试探
	19:[1,2,-.08,.91,.68,"triple"], # 温明珠 带牌抢先
	-1:[-1,0,.06,.33,-.55,"straight"],-2:[1,1,-.04,.74,.34,"single"],
	-3:[-2,-1,.12,.28,-.72,"pair"],-4:[2,2,-.12,.93,.88,"bomb"],
	-5:[0,-1,.11,.39,-.60,"triple_chain"],-6:[1,0,-.05,.65,.23,"pair_chain"],
	-7:[-1,-2,.08,.37,-.75,"triple"]
}

var style:Array=[]
var declined:=""
var ceiling:=0
var next_enemy:=false
var critical:=false
var danger:={}
var two:=false

func _init(id:int=0) -> void:
	style=STYLES.get(id,[])

func margin(stage:int) -> int:
	return 0 if style.is_empty() else int(style[stage])

func prepare(obs:Dictionary) -> void:
	declined=""
	ceiling=0
	if style.is_empty(): return
	var seat:=int(obs.viewer_seat)
	var next:=(seat+2)%3
	next_enemy=seat==obs.landlord or next==obs.landlord
	critical=false
	danger.clear()
	for s in 3:
		if s!=seat and (seat==obs.landlord or s==obs.landlord) and obs.hand_sizes[s]<=2:
			critical=true
			danger["single" if obs.hand_sizes[s]==1 else "pair"]=true
	two=obs.get("ruleset_id","")=="cut_double_v1"
	# A missed response is a weak clue, never proof of the hidden hand.
	var history:Array=obs.get("history",[])
	for i in range(history.size()-1,maxi(0,history.size()-10),-1):
		if history[i].seat!=next: continue
		if history[i].move.type!="pass": break
		var previous:Dictionary=history[i-1].move
		if previous.type=="play":
			declined=previous.pattern
			ceiling=int(previous.main_rank)
		break

func preference(move:Dictionary,lead:bool) -> float:
	if style.is_empty(): return 0.
	var kind:String=move.pattern
	var rank:=int(move.main_rank)
	var pressure:=float(style[3])
	var affinity:String=style[5]
	var group:=kind
	if kind in ["triple_single","triple_pair"]: group="triple"
	if kind in ["airplane_single","airplane_pair"]: group="triple_chain"
	var value:=0.
	if group in ["bomb","rocket"]:
		value=float(style[4])*(13. if two else 10.)
		if group=="bomb" and two: value-=maxi(0,move.cards.size()-4)*(3.-pressure)
	elif lead:
		if group==affinity: value+=8.
		value+=minf(5.,move.cards.size()-1.)*(pressure-.35)
		if next_enemy and kind==declined and rank>=ceiling and rank<=ceiling+2: value+=4.
	else:
		value+=(pressure-.48)*1.65*clampi(rank-7,0,8)
		if rank>=15: value-=4.*(1.-pressure)
	if lead and danger.has(kind): return -65.+rank
	return value*(.26 if critical else 1.)

# Return a mandatory tactical choice only when ordinary style scoring could
# accidentally throw the game. Legal actions are supplied by the rules engine.
func coordinate(obs:Dictionary,plays:Array,skip:Dictionary,counts:Array) -> Dictionary:
	if style.is_empty() or plays.is_empty(): return {}
	var seat:=int(obs.viewer_seat)
	var lord:=int(obs.landlord)
	var next:=(seat+2)%3
	var ally:=3-seat-lord if seat!=lord else -1
	var lead:bool=obs.target.is_empty()
	var partner_play:bool=not lead and ally>=0 and obs.target_seat==ally
	var width:=int(obs.hand_sizes[next])
	var feed:=lead and next==ally and width in [1,2]
	var exposed:=next!=ally and width in [1,2] and int(obs.get("pass_streak",0))==0
	var block:bool=exposed and not lead and obs.target.get("pattern","")==("single" if width==1 else "pair")
	if block and int(obs.target.main_rank)>=(17 if width==1 or two else 15): block=false
	var dodge:=lead and critical and not feed
	if not (partner_play or feed or block or dodge): return {}
	var known:=-1
	if block and next==lord:
		var bottom:Array=obs.get("bottom_cards",[]).duplicate()
		for event in obs.get("history",[]):
			if event.seat==lord:
				for id in event.move.get("cards",[]): bottom.erase(id)
		if bottom.size()==width:
			if Cards.rank_of(bottom.front())==Cards.rank_of(bottom.back()):
				known=Cards.rank_of(bottom.front())
			elif two or not bottom.has(52) or not bottom.has(53):
				block=false
		if known>=0 and known<=int(obs.target.main_rank): block=false
	var choice:Dictionary={}
	var best:=-INF
	var single_risk:=danger.has("single")
	var pair_risk:=danger.has("pair")
	var safe_lead:=false
	for move in plays:
		if move.type=="pass": continue
		if move.cards.size()==obs.hand.size(): return {"move":move,"reason":"play_out"}
		var kind:String=move.pattern
		var rank:=int(move.main_rank)
		var bomb:=kind in ["bomb","rocket"]
		var split:bool=not bomb and (counts[rank]>=4 or (rank>=16 and counts[16]+counts[17]==(4 if two else 2)))
		var score:=-INF
		if feed and kind==("single" if width==1 else "pair") and not split and rank<=11:
			if width==1 and single_risk and rank>6: continue
			score=-rank-5.*float(counts[rank]!=width)
		elif block:
			if bomb:
				score=50.-move.cards.size()*3.-rank*.1
			elif known>=0:
				if rank>=known: score=100.-rank-12.*float(split)
			else:
				if partner_play and rank<13: continue
				score=rank*5.-14.*float(split)
		elif dodge:
			if not bomb and not split and not ((single_risk and kind=="single") or (pair_risk and kind=="pair")):
				safe_lead=true
			if kind=="single" and single_risk and not split: score=rank
		if score>best:
			best=score
			choice=move
	if feed and not choice.is_empty(): return {"move":choice,"reason":"feed_partner"}
	if block and not choice.is_empty(): return {"move":choice,"reason":"cover_exit"}
	if partner_play and not skip.is_empty(): return {"move":skip,"reason":"pass_teammate"}
	if dodge and not safe_lead and not choice.is_empty(): return {"move":choice,"reason":"guard_single"}
	return {}
