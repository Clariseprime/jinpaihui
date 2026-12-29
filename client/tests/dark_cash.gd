extends SceneTree
const Game=preload("res://scripts/doudizhu/dark_match.gd")
const Rules=Game.Rules
func _initialize():
	var wallet=preload("res://scripts/blackjack_session.gd").new()
	wallet.persistence=false
	wallet.now=Time.get_unix_time_from_system()
	wallet.open_betting()
	assert(wallet._valid_manual_snapshot(wallet.snapshot()))
	var t=Game.new(1)
	t.tier=1
	t.bank=[1000,1000,1000,1000]
	for cards in [[8,9],[4,5],[0],[1]]:
		var item=Rules.choices(cards)[0]
		item.points=Rules.points(cards)
		t.plays.append(item)
	t.settle()
	assert(t.changes==[136,-128,-4,-4])
	t.bank=[1000,1,2,3]
	t.plays[0]=Rules.choices([0,1,2,3])[0]
	t.plays[0].points=4
	t.settle()
	assert(t.finished and t.changes==[6,-1,-2,-3])
	var bombs=[[0,1,2,3],[52,106],[0,1,2,3,54],[0,1,2,3,54,55],[52,53,106],[0,1,2,3,54,55,56],[0,1,2,3,54,55,56,57],[52,53,106,107]]
	for i in bombs.size():assert(Rules.choices(bombs[i])[0].mult==[10,15,20,30,40,50,60,100][i])
	assert(Rules.choices([0,4,8,12,16])[0].mult==20)
	assert(Rules.choices([0,1,4,5,8,9])[0].title=="连对")
	assert(Rules.choices([0,1,2,4,5,6])[0].title=="飞机")
	assert(Rules.choices([0,1,4,8,12,16])[-1].title=="顺子")
	assert(Rules.choices([0,1,2]).size()==1)
	var probe=Game.new(17)
	probe.bank=[200,200,200,200]
	probe.deal()
	var repeat=Game.new(17)
	repeat.bank=probe.bank.duplicate()
	repeat.deal()
	assert(probe.arrivals==repeat.arrivals)
	for seat in 4:
		assert(probe.arrivals[seat].size()==6)
		for id in probe.arrivals[seat]:assert(id in probe.hands[seat])
	var total:=0
	for seed_id in 80:
		var g=Game.new(seed_id)
		wallet.cash_balance=20000
		g.bind_wallet(wallet,seed_id%4)
		for step in 5:
			assert(g.hands[0].size()==6+2*step and g.shown[0].size()==2)
			for seat in 4:
				if g.bank[seat]>0:
					assert(g.arrivals[seat].size()>=2)
					assert(g.shown[seat].size()==2 and g.shown[seat][0]!=g.shown[seat][1])
					for id in g.shown[seat]:assert(id in g.arrivals[seat])
			var ids=g.pile+g.used
			for seat in g.hands:ids.append_array(seat)
			ids.sort()
			assert(ids==range(108))
			var pick=g.advise(g.hands[0],0)
			assert(not g.play([pick.cards[0],pick.cards[0]],0))
			assert(g.play(pick.cards,Rules.choices(pick.cards).find(pick.shape)))
			assert(not g.play(pick.cards,0))
			assert(g.changes.reduce(func(a,b):return a+b,0)==0)
			assert(g.changes.min()>=-Game.LIMIT[g.tier] and g.bank.min()>=0)
			wallet.set_meta(&"cloud_reward_lock",1)
			assert(not g.commit_round(wallet))
			wallet.remove_meta(&"cloud_reward_lock")
			assert(g.commit_round(wallet) and not g.commit_round(wallet))
			assert(wallet.cash_balance==g.bank[0])
			total+=1
			if g.finished:break
			g.deal()
	assert(wallet._valid_manual_snapshot(wallet.snapshot()))
	wallet.free()
	print("DARK PASS rounds ",total)
	quit()
