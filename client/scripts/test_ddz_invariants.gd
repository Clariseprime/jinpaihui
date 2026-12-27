extends SceneTree
const Game=preload("res://scripts/doudizhu/session.gd")
const Rules=preload("res://scripts/doudizhu/rules.gd")
const Brain=preload("res://scripts/doudizhu/ai.gd")
const Host=preload("res://scripts/doudizhu_model.gd")
const TIERS=["新手","中级","老手","顶富"]

func send(game: RefCounted, action: Dictionary) -> void:
	var v:Dictionary=game.observe(-1)
	var command:=action.duplicate()
	command.seat=v.current_seat
	command.expected_revision=v.revision
	command.command_id="check-"+str(v.revision)
	assert(game.dispatch(command).ok)
	var snap:Dictionary=game.export_snapshot().snapshot
	assert(game.dispatch(command).ok)
	assert(game.export_snapshot().snapshot==snap)
	assert(Game.new().restore(JSON.parse_string(JSON.stringify(snap))).ok)

func scenario(name:String, cards:Array, sizes:Array, landlord:int, target_seat:int, target:Array, bottom:Array, expected:String) -> void:
	var top: Dictionary={} if target.is_empty() else Rules.legal_moves(target,{})[0]
	var view:={"phase":"playing","hand":cards,"hand_sizes":sizes,"landlord":landlord,"current_seat":0,"viewer_seat":0,"history":[],"target":top,"target_seat":target_seat,"round_id":name,"revision":12,"bottom_cards":bottom,"legal_actions":Rules.legal_moves(cards,top)}
	var results:=[]
	for tier in TIERS:
		var opts:={"difficulty":tier,"seed":"same"}
		var choice:Dictionary=Brain.new().choose_action(view,opts)
		assert(choice.ok)
		var tainted:=view.duplicate(true)
		tainted.snapshot={"hands":[[],[52],[53]]}
		tainted.opponent_hands=[[51,52],[0,1,2]]
		assert(Brain.new().choose_action(tainted,opts).action==choice.action)
		results.append(choice.action.get("pattern",choice.action.type)+str(choice.action.cards))
		if tier=="顶富" and results.back()!=expected:
			push_error(name+" "+str(results))
			failed=true
	print(name," ",results)

var failed:=false

func _initialize() -> void:
	var forged:={"type":"play","pattern":"rocket","cards":[0,1],"main_rank":17}
	assert(not Rules.beats(forged,{}))
	assert(Rules.legal_moves([52,53],forged).is_empty())
	assert(Rules.classify([0,0]).is_empty())
	for i in TIERS.size():
		assert(Host.host_tier_below(TIERS[i])==TIERS[maxi(i-1,0)])
		for start in 3:
			for magnet in [false,true]:
				var game:=Game.new()
				var config:={"round_id":"test-"+str(start),"seed":"30125","ruleset_id":"classic_call_rob_v1","starting_bidder":start,"base_stake":100,"multiplier_cap":16,"difficulty":TIERS[i],"joker_magnet":magnet}
				assert(game.create(config).ok)
				var first:Dictionary=game.export_snapshot().snapshot
				var old:=first.duplicate(true)
				# 随机发牌没有历史评分表。只改标签的残缺档必须拒绝，再构造完整旧格式。
				old.deal_policy.scoring_basis="all_seats_quality_v1"
				assert(not Game.new().restore(old).ok)
				var count:int=Game.DIFFICULTY_CANDIDATES[TIERS[i]]
				old.deal_policy.candidate_count=count
				for field in ["scores","npc_scores","player_scores","seat_scores"]:
					old.deal_policy[field]=[]
				for j in count:
					old.deal_policy.scores.append(6)
					old.deal_policy.npc_scores.append(5)
					old.deal_policy.player_scores.append(1)
					old.deal_policy.seat_scores.append([1,2,3])
				assert(Game.new().restore(old).ok)
				for b in 3: send(game,{"type":"bid","score":0})
				send(game,{"type":"redeal"})
				var next:Dictionary=game.export_snapshot().snapshot
				assert(next.hands!=first.hands)
				if magnet: assert(next.hands[0].has(52) and next.hands[0].has(53))
				for b in 3: send(game,{"type":"bid","score":1 if b==0 else 0})
				var landlord:int=game.observe(-1).landlord
				assert(game.observe(landlord).hand.size()==20)
				send(game,game.observe(landlord).legal_actions[0])
				var played:Dictionary=game.export_snapshot().snapshot
				for key in ["turn","move","target","pass"]:
					var bad:=played.duplicate(true)
					match key:
						"turn": bad.current_seat=landlord
						"move": bad.history[0].move.main_rank=99
						"target": bad.target.pattern="rocket"
						"pass": bad.history[0].move={"type":"pass","cards":[]}
					assert(not Game.new().restore(bad).ok,key)
				send(game,{"type":"pass"})
				send(game,{"type":"pass"})
				assert(game.observe(-1).current_seat==landlord and game.observe(-1).target.is_empty())
	print("INVARIANTS PASS 24 paths + 96 corrupt snapshots")
	scenario("feed", [0,12,13,52],[4,6,1],1,-1,[],[],"single[0]")
	scenario("yield",[16,52,53],[3,1,5],2,1,[8],[],"pass[]")
	scenario("public_rescue",[4,40,52],[3,1,1],2,1,[8],[36],"single[40]")
	scenario("public_safe",[4,40,52],[3,1,1],2,1,[8],[0],"pass[]")
	scenario("landlord_cut",[12,13,24,53],[4,6,1],0,1,[36],[],"single[53]")
	scenario("save_big_joker",[12,13,24,52,53],[5,6,1],0,1,[36],[],"single[52]")
	scenario("finish",[0,1,52,53],[4,2,1],0,-1,[],[],"rocket[52, 53]")
	print("TACTICS FAIL" if failed else "TACTICS PASS")
	quit(1 if failed else 0)
