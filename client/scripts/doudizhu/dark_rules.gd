extends RefCounted
const Cards = preload("res://scripts/doudizhu/cards.gd")
const STARS := {4:10,5:20,6:30,7:50,8:60}
const KINGS := {2:15,3:40,4:100}
const TYPES := ["单牌","对子","三带"]
const RUNS := ["顺子","连对","飞机"]
const MIN_RUN := [5,3,2]

static func points(cards:Array) -> int:
	var total := 0
	for id in cards:
		total += 5 if Cards.rank_of(id)>=16 else 1
	return total

# 同组内先比连续组长度，再比高点；炸弹的倍率顺序恰好等于压制顺序。
static func shape(group:int,title:String,mult:int,length:int,rank:int) -> Dictionary:
	return {"group":group,"title":title,"mult":mult,"power":length*100+rank,"rank":rank,"length":length}

static func choices(cards:Array) -> Array:
	var counts := {}
	var kings := 0
	for id in cards:
		var r := Cards.rank_of(id)
		counts[r] = counts.get(r,0)+1
		if r>=16:kings+=1
	var bomb := {}
	if kings>=2:
		bomb=shape(3,["王炸","三王炸","四王炸"][kings-2],KINGS[kings],KINGS[kings],0)
	for r in range(3,16):
		var n:int=counts.get(r,0)
		if n>=4 and (bomb.is_empty() or STARS[n]>=bomb.mult):
			bomb=shape(3,"%d星炸"%n,STARS[n],STARS[n],r)
	if not bomb.is_empty():return [bomb]
	var options := []
	for g in [2,1,0]:
		var best := {}
		var run := 0
		for r in range(3,18):
			if counts.get(r,0)<g+1:
				run=0
				continue
			run=run+1 if r<=14 else 1
			if run>=MIN_RUN[g]:
				if best.is_empty() or run>=best.length:
					best=shape(g,RUNS[g],20,run,r)
			elif counts[r]==g+1 and (best.is_empty() or best.length==1):
				best=shape(g,TYPES[g],g+2,1,r)
		if not best.is_empty():options.append(best)
	return options

static func describe(s:Dictionary) -> String:
	return s.title+(" · "+Cards.rank_label(s.rank) if s.rank else "")+"  ×%d"%s.mult

static func winners(plays:Array,group:int) -> Array:
	var seats := []
	var high := -1
	for i in plays.size():
		var p:Dictionary=plays[i]
		if p.is_empty() or p.group!=group:continue
		if p.power>high:
			high=p.power
			seats.clear()
		if p.power==high:seats.append(i)
	return seats
