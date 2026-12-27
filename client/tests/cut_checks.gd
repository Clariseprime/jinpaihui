extends SceneTree

const Logic = preload("res://scripts/doudizhu/session.gd")
const Cut = preload("res://scripts/doudizhu/cut.gd")
const Rules = preload("res://scripts/doudizhu/rules.gd")
const AI = preload("res://scripts/doudizhu/ai.gd")
const Cards = preload("res://scripts/doudizhu/cards.gd")
const TIERS := ["新手","中级","老手","顶富"]

func _initialize() -> void:
	var cfg := {"double_deck":true}
	for mode in [1,2]:
		var magnet := Logic.new()
		assert(magnet.create({"ruleset_id":Cut.IDS[mode],"round_id":"magnet","seed":"44","base_stake":1,"joker_magnet":true}).ok)
		for joker in ([52,53] if mode==1 else [52,53,106,107]):
			assert(magnet.observe(0).hand.has(joker))
		var hand := [0,1,2,3,4,5]
		var legal := Rules.legal_moves(hand,{},{"packet_moves":true,"double_deck":mode==2})
		assert(legal.any(func(m): return m.pattern=="four_two_single" and m.cards.size()==6))
		var grouped := [0,1,2,3,4,8,12,24]
		var target := Rules.normalize([48],"single",15)
		var actor := {"ruleset_id":Cut.IDS[mode],"round_id":"tactics","revision":1,"viewer_seat":0,"current_seat":0,"phase":"playing","hand":grouped,"hand_sizes":[8,1,9],"target":target,"target_seat":1,"landlord":1,"legal_actions":Rules.legal_moves(grouped,target,{"packet_moves":true,"double_deck":mode==2})}
		var options := {"difficulty":"顶富","seed":"controls"}
		assert(AI.new().choose_action(actor,options).action.get("pattern","")=="bomb")
		actor.landlord=2
		assert(AI.new().choose_action(actor,options).action.type=="pass")
		if mode==2:
			actor.landlord=1
			actor.hand=[0,1,2,3,54,55,4,8,12]
			actor.hand_sizes[0]=9
			actor.legal_actions=Rules.legal_moves(actor.hand,target,{"packet_moves":true,"double_deck":true})
			assert(AI.new().choose_action(actor,options).action.cards.size()==6)
	print("CUT TACTICS PASS preserve partner, stop opponent, four plus pair, magnet")
	var rocket := Rules.normalize([52,53,106,107],"rocket",17,cfg)
	assert(not rocket.is_empty() and Rules.classify([52,53],cfg).is_empty())
	assert(Rules.classify([54]).is_empty() and Rules.classify([54,54],cfg).is_empty())
	var last := Rules.normalize([48,49,50,51],"bomb",15,cfg)
	for width in range(5,9):
		var bomb := Rules.normalize([0,1,2,3,54,55,56,57].slice(0,width),"bomb",3,cfg)
		assert(Rules.beats(bomb,last,cfg) and not Rules.beats(last,bomb,cfg))
		assert(Rules.beats(rocket,bomb,cfg) and not Rules.beats(bomb,rocket,cfg))
		last=bomb
	for mode in [1,2]:
		var pack := []
		var steps := 0
		var total_bombs := 0
		for i in 40:
			var game := Logic.new()
			var tier: String = TIERS[i%4]
			var cfg_round := {"ruleset_id":Cut.IDS[mode],"round_id":"cut-%d"%i,"previous_pack":pack,"seed":"4421","base_stake":1,"difficulty":tier}
			var result := game.create(cfg_round)
			assert(result.ok,str(result))
			var first: Dictionary = game.export_snapshot().snapshot
			for hand in first.hands:
				for n in Cards.deck_summary(hand,mode==2).counts:
					if n>=4: total_bombs+=1
			assert(first.bottom.size()==(9 if mode==2 else 3))
			assert(first.hands[0].size()==(33 if mode==2 else 17))
			var copy := Logic.new()
			assert(copy.create(cfg_round).ok and copy.export_snapshot().snapshot.hands==first.hands)
			var corrupt := first.duplicate(true)
			corrupt.hands[0][0]=corrupt.hands[1][0]
			assert(not Logic.new().restore(corrupt).ok)
			for step in 240:
				var pub := game.observe(-1)
				if pub.finished: break
				var cmd := {}
				if pub.phase=="redeal_pending": cmd={"type":"redeal"}
				elif pub.phase=="bidding": cmd={"type":"bid","score":0 if i==0 and step<3 else 3}
				else:
					var actor := game.observe(pub.current_seat)
					var decision := AI.new().choose_action(actor,{"difficulty":tier,"seed":"test"})
					assert(decision.ok,str(decision))
					cmd=decision.action.duplicate(true)
				cmd.merge({"seat":pub.current_seat,"command_id":str(step),"expected_revision":pub.revision})
				var done := game.dispatch(cmd)
				assert(done.ok,str([cmd,done]))
				if step%11==0:
					var saved: Dictionary = game.export_snapshot().snapshot
					game=Logic.new()
					var restored := game.restore(JSON.parse_string(JSON.stringify(saved)))
					assert(restored.ok,str(restored))
				steps+=1
			assert(game.settlement().ok)
			var final: Dictionary = game.export_snapshot().snapshot
			assert(Logic.new().restore(final).ok)
			pack=Cut.collected(final)
			assert(pack.size()==54*mode and Cards.deck_summary(pack,mode==2).ok)
		print("CUT PASS mode=",mode," rounds=40 steps=",steps," initial bomb ranks=",total_bombs)
	for mode in 3:
		var bombs := [0,0,0]
		for i in 300:
			var game := Logic.new()
			assert(game.create({"ruleset_id":Cut.IDS[mode],"round_id":"sample-%d"%i,"seed":"683","base_stake":1,"difficulty":"新手"}).ok)
			var snap: Dictionary=game.export_snapshot().snapshot
			for seat in 3:
				for n in Cards.deck_summary(snap.hands[seat],mode==2).counts:
					if n>=4: bombs[seat]+=1
		print("SAMPLE mode=",mode," 300 opening deals bomb ranks per seat=",bombs)
	quit()
