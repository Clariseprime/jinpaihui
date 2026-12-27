extends SceneTree
const Game=preload("res://scripts/doudizhu/session.gd")
const Brain=preload("res://scripts/doudizhu/ai.gd")
const TIERS=["新手","中级","老手","顶富"]
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var tier:String=TIERS[int(args[0])]
	var candidate=load(args[4]).new() if args.size()>4 else Brain.new()
	var reference=load(args[2]).new()
	var start:=Time.get_ticks_msec()
	var data:={"n":0,"L":0,"F":0,"turn":0,"bomb":0,"held":0,"short":0,"yield":0,"end":0,"endwin":0,"miss":0,"moves":0,"us":0,"fallback":0}
	var offset:=int(args[3]) if args.size()>3 else 0
	for i in range(offset, offset+int(args[1])):
		var landlord:=i%3
		for focus in 3:
			var game=Game.new()
			assert(game.create({"round_id":"match-"+str(i),"ruleset_id":"classic_call_rob_v1","seed":str(10001+i),"starting_bidder":landlord,"base_stake":100,"multiplier_cap":16,"difficulty":"新手"}).ok)
			var seat:=landlord
			var pending:=false
			var late:=false
			for turn in 200:
				var obs:Dictionary=game.observe(seat)
				assert(obs.current_seat==seat)
				var act:Dictionary
				if turn<3:
					act={"type":"bid","score":1 if turn==0 else 0}
				else:
					assert(obs.landlord==landlord)
					if turn==3: assert(obs.hand_sizes[landlord]==20 and obs.hand_sizes[(landlord+1)%3]==17 and obs.hand_sizes[(landlord+2)%3]==17)
					data.turn+=1
					var brain=candidate if seat==focus else reference
					var t:=Time.get_ticks_usec()
					var decision:Dictionary=brain.choose_action(obs,{"difficulty":tier if seat==focus else "中级","seed":"freeze"})
					assert(decision.ok)
					act=decision.action
					if seat==focus:
						data.us+=Time.get_ticks_usec()-t
						data.moves+=1
						data.fallback+=int(decision.fallback_used)
						late=late or obs.hand.size()<=5
						if pending: data.held+=int(obs.target.is_empty())
						pending=act.get("pattern","") in ["rocket","bomb"]
						data.bomb+=int(pending)
						if focus!=landlord and obs.target_seat>=0 and obs.target_seat!=landlord and obs.hand_sizes[obs.target_seat]<=3:
							data.short+=1
							data.yield+=int(act.type=="pass")
						if act.get("cards",[]).size()!=obs.hand.size():
							for m in obs.legal_actions:
								if m.get("cards",[]).size()==obs.hand.size():
									data.miss+=1
									break
				var cmd:=act.duplicate()
				cmd.seat=seat
				cmd.expected_revision=obs.revision
				cmd.command_id="m"+str(turn)
				var result:Dictionary=game.dispatch(cmd)
				assert(result.ok,str(result))
				if turn>=3 and act.get("cards",[]).size()==obs.hand.size():
					var final:Dictionary=game.observe(-1)
					assert(final.finished and final.winner_side==("landlord" if seat==landlord else "farmers"))
					var win:=int((seat==landlord)==(focus==landlord))
					data.n+=1
					data["L" if focus==landlord else "F"]+=win
					data.end+=int(late)
					data.endwin+=int(late)*win
					data.held+=int(pending and seat==focus)
					break
				seat=(seat+(1 if turn<3 else 2))%3
				assert(turn<199)
		if i-offset in [0,9,49,99,199,499] or (i+1)%250==0 or i+1==int(args[1])+offset:
			print(tier," ",Time.get_ticks_msec()-start," ",JSON.stringify(data))
	quit()
