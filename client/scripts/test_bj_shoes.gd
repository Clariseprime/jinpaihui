extends SceneTree

class Table extends "res://scripts/blackjack_session.gd":
	var fixed := 0
	func shuffled_shoe() -> Array:
		rng.seed = fixed
		return super.shuffled_shoe()

func _initialize():
	for tier in 4:
		var s := Table.new()
		s.persistence = false
		s.now = 1800000000
		s.at_table = true
		s.table_tier = tier
		s.npc_bet_rng.seed = 137
		var d := {"first":{}, "up":{}, "down":{}, "natural":[0,0,0,0], "bust":[0,0,0,0], "wl":[[0,0,0],[0,0,0],[0,0,0]], "replaced":0,"short":0,"net":0}
		for i in 25000:
			s.balance = 1000000
			s.npc_banks = {"luo":30000,"shen":24000}
			s.seat_ledger.clear()
			s.pending_activity_events.clear()
			s.fixed = 2026121300+i
			s.open_betting()
			assert(s.begin_round(true,s.Tables.minimum("blackjack",tier)))
			var pack := s.shoe.duplicate()
			assert(pack.size()==312)
			var counts := {}
			for card in pack:
				var key:String = card.rank+card.suit
				counts[key] = counts.get(key,0)+1
			assert(counts.size()==52 and counts.values().all(func(x):return x==6))
			s.tick(s.next_at)
			s.tick(s.next_at)
			var seats := [s.player,s.npcs[0],s.npcs[1],s.dealer]
			for k in 4:
				var hand:Array = seats[k].cards
				assert(hand[0]==pack[311-[2,0,1,3][k]] and hand[1]==pack[307-[2,0,1,3][k]])
				d.natural[k]+=int(s.total(hand).points==21)
			var up := s.public_card_index(s.dealer.cards)
			for pair in [[d.first,str(s.total(s.player.cards).points)],[d.up,s.dealer.cards[up].rank],[d.down,s.dealer.cards[1-up].rank]]:
				pair[0][pair[1]]=pair[0].get(pair[1],0)+1
			while s.phase=="acting":
				if s.total(s.player.cards).points<17: s.hit()
				else: s.stand()
			while s.phase=="npc-acting": s.tick(s.next_at)
			var prior := [s.npcs[0].cards.duplicate(),s.npcs[1].cards.duplicate()]
			while s.phase=="dealer": s.tick(s.next_at)
			assert(s.phase=="revealing")
			assert(s.valid_round(s.game_snapshot()))
			for k in 4:
				d.bust[k]+=int(s.total(seats[k].cards).points>21)
				if k<3:
					var r := s.outcome(seats[k].cards,s.dealer.cards,seats[k].stake)
					assert(r.result==seats[k].result)
					d.wl[k][{"赢":0,"Blackjack":0,"输":1,"和":2}[r.result]]+=1
			for k in 2: d.replaced+=int(prior[k]!=s.npcs[k].cards)
			d.short+=int(s.shoe.size()+s.player.cards.size()+s.dealer.cards.size()+s.npcs[0].cards.size()+s.npcs[1].cards.size()!=312)
			d.net+=s.balance-1000000
		print("SIM ",tier," ",JSON.stringify(d))
		s.free()
	quit()
