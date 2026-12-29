extends RefCounted
const Rules=preload("res://scripts/doudizhu/dark_rules.gd")
const Cards=Rules.Cards
var hands:=[[],[],[],[]]
var shown:=[[],[],[],[]]
const UNIT:=[1,2,5,10]
const LIMIT:=[80,320,800,3200]
const MINIMUM:=[40,1600,3200,6400]
const NPC=preload("res://scripts/doudizhu_npcs.gd")
const Tx=preload("res://scripts/wallet_transaction.gd")
var bank:=[0,0,0,0]
var tier:=0
var keys:=[]
var initial:=0
var paid_round:=0
var before_cash:=0

func bind_wallet(wallet,level:int) -> void:
	tier=level
	initial=wallet.cash_balance
	bank[0]=initial
	var ids:=NPC.IDS.duplicate()
	ids.erase(int(wallet.player_profile.avatar))
	shuffle(ids)
	for i in 3:
		var gen:=0
		var key:="%d:0"%ids[i]
		while wallet.doudizhu_npc_accounts.get(key,1)<=0:
			gen+=1
			key="%d:%d"%[ids[i],gen]
		keys.append(key)
		bank[i+1]=int(wallet.doudizhu_npc_accounts.get(key,maxi(1600,LIMIT[tier]*8)))
	deal()

func commit_round(wallet) -> bool:
	if not revealed or paid_round!=round_no-1 or before_cash!=wallet.cash_balance:return false
	var accounts:Dictionary=wallet.doudizhu_npc_accounts.duplicate()
	for i in 3:accounts[keys[i]]=int(bank[i+1])
	if not Tx.apply(wallet,{"cash_balance":int(bank[0]),"doudizhu_npc_accounts":accounts}):return false
	paid_round=round_no
	wallet.changed.emit()
	return true
var pile:=[]
var used:=[]
var round_no:=0
var revealed:=false
var finished:=false
var plays:=[]
var changes:=[]
var records:=[]
var rng:=RandomNumberGenerator.new()

func shuffle(a:Array) -> void:
	for i in range(a.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var t=a[i]
		a[i]=a[j]
		a[j]=t

func _init(seed_value:int=-1):
	if seed_value<0:rng.randomize()
	else:rng.seed=seed_value
	pile=range(108)
	shuffle(pile)

# 每一拍从同一副牌堆轮发，记录本轮到手顺序。理牌只改变 hands 的顺序。
const TARGETS:=[6,8,10,12,14]
var arrivals:=[[],[],[],[]]

# 每轮重新合池，全部座位共享同一套实体牌。先抽牌型骨架，再补随机带牌。
# 表内为连续点数个数、每点张数；首轮侧重短组合，后续增加长牌。
const PATTERNS:=[
	[[3,2],[3,2],[3,2],[5,1],[1,3],[1,3],[1,2],[1,2],[1,2]],
	[[3,2],[4,2],[3,2],[6,1],[5,1],[1,3],[1,3],[2,3],[1,2]],
	[[3,2],[4,2],[5,2],[6,1],[7,1],[5,1],[1,3],[2,3],[1,3]],
	[[4,2],[5,2],[6,1],[7,1],[8,1],[2,3],[3,3],[1,3]],
	[[5,2],[6,2],[7,1],[8,1],[9,1],[2,3],[3,3],[4,2],[1,3],[1,3],[1,3]]
]

func plan_hand(held:Array,slots:int,bins:Dictionary)->Array:
	var planned:=[]
	var counts:={}
	for id in held:
		var rank:=Cards.rank_of(id)
		counts[rank]=counts.get(rank,0)+1
	var ranks:=counts.keys()
	shuffle(ranks)
	ranks.sort_custom(func(a,b):return counts[a]>counts[b])
	# 留下成组的牌，有机会在之后的轮次续成更大的组合。
	for rank in ranks:
		if rank>15 or counts[rank]<2:continue
		var chance:=.68 if counts[rank]>=4 else (.35 if counts[rank]==3 else .24)
		if rng.randf()<chance:
			var amount:=mini(slots,mini(bins[rank].size(),rng.randi_range(1,3) if counts[rank]>=4 else 1))
			for j in amount:planned.append(bins[rank].pop_back())
		break
	var pool:Array=PATTERNS[round_no-1].duplicate()
	shuffle(pool)
	if planned.is_empty() and rng.randf()<.07:pool.push_front([1,rng.randi_range(4,mini(6,slots)) if slots>=4 else 3])
	pool.append_array([[1,3],[1,2]])
	for pattern in pool:
		var length:int=pattern[0]
		var copies:int=pattern[1]
		var starts:=range(3,16 if length==1 else 16-length)
		shuffle(starts)
		for start in starts:
			var need:=[]
			for rank in range(start,start+length):
				var n:=maxi(0,copies-int(counts.get(rank,0)))
				if bins[rank].size()<n:
					need.clear()
					break
				for j in n:need.append(rank)
			if need.is_empty() or need.size()+planned.size()>slots:continue
			for rank in need:planned.append(bins[rank].pop_back())
			if length==1 and copies==2 and slots-planned.size()>=2:
				for other in starts:
					if other!=start and bins[other].size()>=2:
						planned.append(bins[other].pop_back())
						planned.append(bins[other].pop_back())
						break
			return planned
	return planned

func distribute(target:int):
	var bins:={}
	for rank in range(3,18):bins[rank]=[]
	var available:=range(108)
	used.clear()
	for hand in hands:
		for id in hand:available.erase(id)
	shuffle(available)
	for id in available:bins[Cards.rank_of(id)].append(id)
	var seats:=[0,1,2,3]
	shuffle(seats)
	for i in seats:
		if bank[i]>0:arrivals[i]=plan_hand(hands[i],target-hands[i].size(),bins)
	pile=[]
	for bucket in bins.values():pile.append_array(bucket)
	shuffle(pile)
	for i in seats:
		if bank[i]<=0:continue
		var combined:Array=hands[i]+arrivals[i]
		while combined.size()<target:
			# 随机带牌尽量不把设计好的连牌挤成炸弹。
			var id:int=pile.pop_back()
			for attempt in 6:
				var rank:=Cards.rank_of(id)
				var matches:=0
				for other in combined:
					var r:=Cards.rank_of(other)
					if r==rank or (r>=16 and rank>=16):matches+=1
				if matches<(1 if rank>=16 else 3):break
				pile.push_front(id)
				id=pile.pop_back()
			arrivals[i].append(id)
			combined.append(id)
		shuffle(arrivals[i])
	for beat in target:
		for i in 4:
			if beat<arrivals[i].size():hands[i].append(arrivals[i][beat])

func deal() -> void:
	if finished or round_no>=TARGETS.size() or paid_round!=round_no or (round_no>0 and not revealed):return
	round_no+=1
	revealed=false
	plays.clear()
	arrivals=[[],[],[],[]]
	var target:int=TARGETS[round_no-1]
	for i in 4:
		shown[i]=[]
		if bank[i]<=0:
			used.append_array(hands[i])
			hands[i]=[]
	distribute(target)
	for i in 4:
		# 明牌与发牌先后分开；只抽本轮新牌，避免改变留牌的暗置状态。
		var candidates:Array=arrivals[i].duplicate()
		shuffle(candidates)
		shown[i]=candidates.slice(0,2)
		hands[i].sort_custom(func(a,b):return Cards.rank_of(a)>Cards.rank_of(b))

# 仅接收本座手牌与桌面明牌，不读取对手选择。末轮不再留牌。
func advise(hand:Array,seat:int) -> Dictionary:
	var options:=Rules.choices(hand)
	var choice:Dictionary=options[0]
	var best:=-1
	for opt in options:
		var score:int=opt.mult*8+opt.rank
		for j in 4:
			if tier>0 and j!=seat and not shown[j].is_empty():
				var hint:Dictionary=Rules.choices(shown[j])[0]
				if hint.group==opt.group:score+=12 if opt.power>hint.power else -8
		if opt.group==seat%3:score+=6
		if tier==0:score+=rng.randi_range(-10,10)
		if score>best:
			best=score
			choice=opt
	var take:=hand.duplicate()
	if tier>=2 and round_no<5 and choice.group!=3:
		for id in hand:
			var rank:=Cards.rank_of(id)
			if rank<14 or (rank<=choice.rank and rank>choice.rank-choice.length):continue
			if seat==1 and rank<16:continue
			var trial:=take.duplicate()
			trial.erase(id)
			if choice in Rules.choices(trial):take=trial
	return {"cards":take,"shape":choice}

func play(cards:Array,index:int) -> bool:
	if revealed or finished or bank[0]<=0 or cards.is_empty():return false
	var check:Array=hands[0].duplicate()
	for id in cards:
		if not check.has(id):return false
		check.erase(id)
	var options:=Rules.choices(cards)
	if index<0 or index>=options.size():return false
	var picks:=[{"cards":cards.duplicate(),"shape":options[index]}]
	for i in range(1,4):
		picks.append(advise(hands[i],i) if bank[i]>0 else {})
	for i in 4:
		if picks[i].is_empty():
			plays.append({})
			continue
		var p:Dictionary=picks[i].shape.duplicate()
		p.cards=picks[i].cards
		p.points=Rules.points(p.cards)
		for id in p.cards:
			hands[i].erase(id)
			used.append(id)
		plays.append(p)
	revealed=true
	settle()
	return true

# 每轮单独限制各座支出，并列赢家按应得比例分配，尾数按座次分。
func settle() -> void:
	var start:=bank.duplicate()
	before_cash=bank[0]
	var spent:=[0,0,0,0]
	records=[]
	for group in [3,2,1,0]:
		var wins:=Rules.winners(plays,group)
		if wins.is_empty():continue
		var victims:=[]
		var bonus:=0
		for i in 4:
			if not plays[i].is_empty() and plays[i].group==group and i not in wins:
				victims.append(i)
				bonus+=plays[i].points
		for i in 4:
			if i in wins or plays[i].is_empty():continue
			var due:=[]
			var total:=0
			for j in wins:
				var p:Dictionary=plays[j]
				var amount:int=p.points*p.mult
				if i in victims:amount=(p.points+bonus)*p.mult*5*victims.size()
				amount*=UNIT[tier]
				due.append(amount)
				total+=amount
			var budget:int=mini(mini(bank[i],total),LIMIT[tier]-spent[i])
			spent[i]+=budget
			var paid:=0
			for k in wins.size():
				var share:=floori(float(due[k])*budget/total)
				due[k]=share
				paid+=share
			for k in budget-paid:due[k]+=1
			for k in wins.size():
				bank[i]-=due[k]
				bank[wins[k]]+=due[k]
				records.append([i,wins[k],due[k],5*victims.size() if i in victims else 0])
		if group==3:break
	changes=[]
	for i in 4:changes.append(bank[i]-start[i])
	finished=round_no==5 or bank.count(0)>=3

func spectator_round() -> void:
	if revealed or finished or bank[0]!=0:return
	plays=[{}]
	for i in range(1,4):
		if bank[i]==0:
			plays.append({})
			continue
		var pick:=advise(hands[i],i)
		var p:Dictionary=pick.shape.duplicate()
		p.cards=pick.cards
		p.points=Rules.points(p.cards)
		for id in p.cards:
			hands[i].erase(id)
			used.append(id)
		plays.append(p)
	revealed=true
	settle()
