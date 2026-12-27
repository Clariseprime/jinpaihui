extends SceneTree
const S = preload("res://scripts/blackjack_session.gd")

class MemoryTable extends "res://scripts/blackjack_session.gd":
	var fail := false
	var writes := 0
	var saved := {}
	func write_live_snapshot(data: Dictionary) -> bool:
		writes += 1
		if fail: return false
		saved = data.duplicate(true)
		return true

func cards(ranks: String) -> Array:
	var out := []
	for r in ranks.split(","):
		out.append({"rank":r,"suit":"♠"})
	return out

func setup(seq: String) -> MemoryTable:
	var s := MemoryTable.new()
	s.persistence = false
	s.now = 1800000000
	s.enter_table()
	s.table_tier = 0
	s.npc_bet_rng.seed = 64
	s.open_betting()
	s.add_chip(100)
	assert(s.confirm_bet() and not s.confirm_bet())
	var front := []
	for rank in seq.split(","):
		var index := s.shoe.find_custom(func(c): return c.rank==rank)
		front.push_front(s.shoe.pop_at(index))
	s.shoe.append_array(front)
	s.rng.seed = 45
	return s

func reload_table(s: MemoryTable) -> MemoryTable:
	var t := MemoryTable.new()
	t.persistence = false
	t.now = s.now
	assert(t.restore(JSON.parse_string(JSON.stringify(s.snapshot()))))
	t.enter_table()
	assert(t.npc_bet_rng.state==s.npc_bet_rng.state and t.rng.state==s.rng.state)
	return t

func finish(s: MemoryTable):
	for n in 80:
		if s.phase=="result": return
		if s.phase=="acting": s.stand()
		else: s.tick(s.next_at)
	assert(false,"round stalled")

func _initialize():
	for row in [["10,9","10,7","赢",200],["10,6","10,7","输",0],["10,9,5","10,9,6","输",0],["10,7","10,9,6","赢",200],["9,9","10,8","和",100],["A,Q","10,5,6","Blackjack",250],["10,5,6","A,Q","输",0],["A,J","A,K","和",100],["10,5,6","10,6,5","和",100]]:
		var r := S.outcome(cards(row[0]),cards(row[1]),100)
		assert(r.result==row[2] and r.returned==row[3])
	assert(S.total(cards("A,A,A,8")).points==21 and S.total(cards("A,A,9,9")).points==20)
	var s := setup("A,10,10,10,K,6,9,7,8")
	s.tick(s.next_at)
	var twin := reload_table(s)
	for t in [s,twin]:
		t.tick(t.next_at)
		assert(t.phase=="acting" and not t.house_revealed())
		var hole = t.dealer.cards[1].uid
		t.stand()
		t.stand()
		t.leave_table()
		var paused = t.shoe.size()
		t.tick(t.now+500)
		assert(t.shoe.size()==paused)
		t.enter_table()
		finish(t)
		assert(t.house_revealed() and t.dealer.cards[1].uid==hole)
		assert(t.player.result=="赢" and t.npcs[0].result=="Blackjack" and t.npcs[1].result=="输")
		assert(t.completed_rounds==1 and t.seat_rounds()==1)
		t.npc_step()
		t.deal_step()
		t.dealer_step()
		t.settle()
		assert(t.completed_rounds==1 and t.player.cards.size()==2)
	assert(s.balance==twin.balance and s.npc_banks==twin.npc_banks and s.shoe.size()==twin.shoe.size())
	twin.free()
	var bad := s.snapshot().duplicate(true)
	bad.shoe[1]=bad.shoe[0]
	assert(not s.restore(bad))
	s.next_round()
	s.next_round()
	assert(s.phase=="betting" and s.shoe.is_empty())
	s.all_in()
	twin=reload_table(s)
	assert(twin.select_table_tier(0) and twin.draft_total()==5000)
	twin.leave_table()
	assert(twin.draft.is_empty())
	twin.free()
	s.free()
	for pair in ["A,10","K,A"]:
		var ranks: PackedStringArray = pair.split(",")
		s=setup("3,4,A,"+ranks[0]+",5,6,K,"+ranks[1])
		s.tick(s.next_at)
		s.tick(s.next_at)
		assert(s.phase=="dealer" and not s.can_act())
		finish(s)
		assert(s.player.result=="和" and s.npcs[0].cards.size()==2)
		s.free()
	s=setup("10,10,3,10,8,9,4,7,2,10")
	s.tick(s.next_at)
	s.tick(s.next_at)
	s.balance=50
	var quote := s.request_double()
	s.cue.connect(func(_name): s.hit(),CONNECT_ONE_SHOT)
	s.hit()
	assert(s.player.cards.size()==3 and not s.confirm_short_double(quote))
	assert(s.confirm_short_double(s.request_double()) and s.balance==0)
	assert(not s.apply_double(1))
	s.free()
	s=setup("10,10,10,10,8,9,9,7")
	s.tick(s.next_at)
	s.tick(s.next_at)
	assert(s.request_double().status=="applied" and s.request_double(true).status=="applied")
	assert(not s.apply_double(400))
	s.stand()
	while s.phase=="npc-acting": s.tick(s.next_at)
	s.persistence=true
	s.fail=true
	var before := s.balance
	s.tick(s.next_at)
	assert(s.phase=="dealer" and s.balance==before and s.completed_rounds==0 and s.writes==1)
	s.fail=false
	s.tick(s.next_at)
	assert(s.writes==2 and s.player.returned==672 and s.seat_net()==272 and s.completed_rounds==1)
	twin=MemoryTable.new()
	twin.persistence=false
	assert(twin.restore(JSON.parse_string(JSON.stringify(s.saved))))
	twin.enter_table()
	finish(twin)
	assert(twin.balance==s.balance and twin.completed_rounds==1 and twin.seat_rounds()==1)
	twin.free()
	s.free()
	s=setup("10,10,10,10,8,9,9,7")
	var legacy := s.snapshot().duplicate(true)
	legacy.dealer.erase("packs")
	legacy.dealer.erase("discards")
	legacy.erase("npc_bet_state")
	for c in legacy.shoe: c.erase("uid")
	twin=MemoryTable.new()
	twin.persistence=false
	assert(twin.restore(JSON.parse_string(JSON.stringify(legacy))))
	twin.enter_table()
	finish(twin)
	assert(twin.player.result=="赢" and twin.completed_rounds==1)
	twin.free()
	s.shoe=s.shoe.slice(-11)
	var top=s.draw_card()
	assert(top.uid>=312 and s.shoe.size()==322 and s.dealer.packs==2)
	s.free()
	print("BJ_INTEGRITY PASS outcomes=9 replay pause all-in duplicate natural stale-double reentrant-hit payout-retry restart refill")
	quit()
