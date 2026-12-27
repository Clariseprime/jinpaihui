extends SceneTree
const Game=preload("res://scripts/doudizhu/session.gd")
const Rules=preload("res://scripts/doudizhu/rules.gd")
const Brain=preload("res://scripts/doudizhu/ai.gd")
const Mind=preload("res://scripts/doudizhu/table_mind.gd")
const Cut=preload("res://scripts/doudizhu/cut.gd")
const TIERS=["新手","中级","老手","顶富"]
var checks:=0
func check(mode:int,hand:Array,sizes:Array,lord:int,owner:int,target:Array,bottom:Array,want:Array)->void:
	var opts:={"double_deck":mode==2}
	var top:Dictionary={} if target.is_empty() else Rules.legal_moves(target,{},opts)[0]
	var obs:={"ruleset_id":Cut.IDS[mode],"phase":"playing","hand":hand,"hand_sizes":sizes,"landlord":lord,"current_seat":0,"viewer_seat":0,"history":[],"target":top,"target_seat":owner,"round_id":"team","revision":12,"bottom_cards":bottom,"legal_actions":Rules.legal_moves(hand,top,opts)}
	for id in Mind.STYLES:
		for tier in TIERS:
			var d:=Brain.new(id).choose_action(obs,{"difficulty":tier,"seed":"same"})
			assert(d.ok and d.action.cards==want,str([mode,id,tier,hand,want,d]))
			checks+=1

func _initialize()->void:
	var ids:=Mind.STYLES.keys()
	var n:=int(OS.get_cmdline_user_args()[0])
	for mode in 3:
		check(mode,[0,12,13,52],[4,6,1],1,-1,[],[],[0])
		check(mode,[0,12,13,52],[4,6,2],1,-1,[],[],[12,13])
		check(mode,[4,40,52],[3,1,1],2,1,[8],[36],[40])
		check(mode,[4,40,52],[3,1,1],2,1,[8],[0],[])
		check(mode,[4,40,52],[3,1,5],2,1,[8],[],[])
		check(mode,[40],[1,1,5],2,1,[8],[],[40])
		check(mode,[12,13,24,53],[4,5,1],0,1,[36],[],[53])
		if mode==2: check(mode,[0,1,2,3,54,55,56,57,12,24,25],[11,6,1],1,-1,[],[],[12])
		var distinct:=0
		var reasons:={}
		var moves:=0
		var done:=0
		var start:=Time.get_ticks_msec()
		for i in n:
			var landlord:=i%3
			var tier:String=TIERS[i%4]
			var game=Game.new()
			assert(game.create({"round_id":"match-"+str(i),"ruleset_id":Cut.IDS[mode],"seed":str(10001+i),"starting_bidder":landlord,"base_stake":100,"multiplier_cap":16,"difficulty":tier}).ok)
			var seat:=landlord
			var pending:=false
			var late:=false
			for turn in 240:
				var obs:Dictionary=game.observe(seat)
				assert(obs.current_seat==seat)
				var act:Dictionary
				if turn<3:
					act={"type":"bid","score":1 if turn==0 else 0}
				else:
					var brain:=Brain.new(ids[(i*3+seat)%ids.size()])
					if turn==3:
						var choices:={}
						for id in ids:
							var probe:=Brain.new(id).choose_action(obs,{"difficulty":"中级","seed":"freeze"})
							assert(probe.ok)
							choices[str(probe.action.cards)]=true
						if choices.size()>1: distinct+=1
					var decision:=brain.choose_action(obs,{"difficulty":tier,"seed":"freeze"})
					assert(decision.ok)
					act=decision.action
					moves+=1
					var key:String=decision.reason_code
					reasons[key]=reasons.get(key,0)+1
					for m in obs.legal_actions:
						if m.get("cards",[]).size()==obs.hand.size(): assert(act.cards.size()==obs.hand.size())
				var cmd:=act.duplicate()
				cmd.seat=seat
				cmd.expected_revision=obs.revision
				cmd.command_id="m"+str(turn)
				var result:Dictionary=game.dispatch(cmd)
				assert(result.ok,str(result))
				if turn>=3 and act.get("cards",[]).size()==obs.hand.size():
					var final:Dictionary=game.observe(-1)
					assert(final.finished and final.winner_side==("landlord" if seat==landlord else "farmers"))
					done+=1
					break
				seat=(seat+(1 if turn<3 else 2))%3
		assert(done==n)
		print("Same opening hand, different choices: ",distinct,"/",n)
		if n>=40: assert(distinct>0)
		print(Cut.IDS[mode]," rounds=",done," moves=",moves," ms=",Time.get_ticks_msec()-start," reasons=",reasons)
	assert(checks==1760)
	print("MINDS PASS ",checks)
	quit()
