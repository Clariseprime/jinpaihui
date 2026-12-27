extends SceneTree

# Updated for player-driven rounds; not executed as part of the UI delivery.
const Session = preload("res://scripts/blackjack_session.gd")
var checks := 0
var failures := 0

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func hand(values: Array) -> Array:
	var cards: Array = []
	for value in values:
		cards.append({"rank": value, "suit": "♠"})
	return cards

func advance(session: Node) -> void:
	for i in 100:
		var due: float = session.next_due()
		if due <= 0:
			return
		session.tick(due + 0.01)
	expect(false, "Finite round animation must finish")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	expect(Session.total(hand(["A", "A", "9"])).points == 21, "Aces soften")
	expect(Session.total(hand(["A", "6"])).soft, "Soft17")
	expect(Session.outcome(hand(["A", "K"]), hand(["10", "9"]), 200).returned == 500, "Blackjack3:2")
	expect(Session.outcome(hand(["10", "8"]), hand(["9", "9"]), 200).returned == 200, "Push refund")
	var session := Session.new()
	session.persistence = false
	session.now = 1000
	root.add_child(session)
	session.rng.seed = 123
	expect(session.phase == "betting" and session.player.is_empty(), "Initial betting")
	session.tick(5000)
	expect(session.npcs[0].cards.is_empty() and session.dealer.cards.is_empty(), "No independent lobby game")
	var spoken: Array[String] = []
	session.dealer_voice.connect(func(kind: String): spoken.append(kind))
	session.enter_table()
	session.add_chip(100)
	session.add_chip(100)
	session.add_chip(500)
	session.undo_chip()
	expect(session.balance == 12000 and session.draft_total() == 200, "Unconfirmed draft free")
	expect(session.confirm_bet() and session.balance == 11800, "Debit once")
	expect(not session.confirm_bet() and session.balance == 11800, "Duplicate confirm rejected")
	expect(spoken == ["deal"], "Only a successful confirmation announces dealing")
	advance(session)
	session.phase = "acting"
	session.player.cards = hand(["5", "5"])
	session.player.stood = false
	session.dealer.cards = hand(["A", "6"])
	session.dealer_visible = false
	for npc in session.npcs:
		npc.cards = hand(["10", "8"])
		npc.stood = true
	var frozen: Dictionary = session.snapshot().duplicate(true)
	session.tick(session.now + 3600)
	expect(session.phase == "acting" and session.player.cards == frozen.player.cards, "Player turn has no timeout")
	expect(session.npcs[0].cards == frozen.npcs[0].cards and not session.dealer_visible, "NPC and dealer wait for player")
	session.stand()
	expect(session.phase == "dealer", "Stand starts house phase")
	expect(spoken.back() == "stand", "Stand announces once after the action")
	session.tick(session.next_at + 0.01)
	expect(session.dealer.cards.size() == 3, "H17 still hits")
	session.leave_table()
	var paused: Dictionary = session.snapshot().duplicate(true)
	session.tick(session.now + 86400)
	expect(session.phase == paused.phase and session.balance == int(paused.balance) and session.dealer.cards == paused.dealer.cards, "Leaving pauses paid round")
	session.enter_table()
	advance(session)
	expect(session.phase == "result", "Resolution finishes")
	var settled: int = session.balance
	session.tick(session.now + 86400)
	expect(session.phase == "result" and session.balance == settled, "Result waits; no auto renewal")
	session.next_round()
	expect(session.phase == "betting" and session.balance == settled, "Next round only opens draft")
	expect(spoken.slice(-2) == ["next", "bet"], "Result and next betting phase announce in order")
	expect(session.dealer.cards.is_empty() and session.npcs[0].cards.is_empty(), "No cards before confirm")
	var restored := Session.new()
	expect(restored.restore(JSON.parse_string(JSON.stringify(session.snapshot()))), "New snapshot restores")
	expect(not restored.restore({"version": 1, "balance": -1}), "Bad save rejected")
	restored.free()
	session.free()
	print("PASS" if failures == 0 else "FAIL", " player-driven checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
