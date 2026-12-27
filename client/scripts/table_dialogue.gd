extends Node

signal spoken(speaker: String, text: String)
signal dismissed

const BANK_PATH := "res://assets/dialogue/blackjack_v1_1.json"
const NAMES := {"luo": "罗谦", "shen": "沈知夏"}
var session: Node
var npc_only := false
var bank: Dictionary
var random := RandomNumberGenerator.new()
var previous := {}
var pending := {}
var elapsed := 0.0
var last_spoke := -20.0
var expires := 0.0
var count := 0
var adjustments := 0
var idle_done := false
var last_text := ""
var last_speaker := ""

func _ready() -> void:
	random.randomize()
	bank = JSON.parse_string(FileAccess.get_file_as_string(BANK_PATH))
	assert(bank.has("sections") and bank.has("events"))
	session.changed.connect(observe)
	previous = snapshot()
	if session.phase == "betting":
		offer("1.1", 60, "荷官")

func snapshot() -> Dictionary:
	return {"phase": session.phase, "round": session.completed_rounds, "draft": session.draft_total(), "cards": session.player.get("cards", []).size(), "points": session.total(session.player.get("cards", [])).points, "revealed": session.npcs.map(func(npc): return bool(npc.get("revealed", false))), "at": elapsed}

func category(phase: String) -> String:
	return "result" if phase in ["revealing", "result"] else phase

func _process(delta: float) -> void:
	elapsed += delta
	if expires > 0 and elapsed >= expires:
		expires = 0
		dismissed.emit()
	if not pending.is_empty() and elapsed - last_spoke >= 6.0:
		var next := pending.duplicate()
		pending.clear()
		if next.phase == category(session.phase) and next.round == session.completed_rounds:
			play_line(next.line)
	if not idle_done and session.phase == "acting" and elapsed - float(previous.get("at", elapsed)) >= 12.0:
		idle_done = true
		offer("1.8", 10)

func observe() -> void:
	var next := snapshot()
	var changed_phase: bool = next.phase != previous.phase
	if next.round != previous.round or category(next.phase) != category(previous.phase):
		pending.clear()
	if next.phase == "betting" and changed_phase:
		expires = 0
		dismissed.emit()
		count = 0
		adjustments = 0
		idle_done = false
	elif next.phase == "betting" and next.draft != previous.draft:
		adjustments += 1
		if adjustments == 4:
			offer("1.5", 20, "沈知夏")
	elif next.phase == "dealing" and changed_phase:
		offer("1.4" if int(session.player.get("stake", 0)) >= 1000 else "1.3", 55)
	elif previous.phase == "dealing" and next.cards >= 2 and next.phase != "dealing":
		if next.points == 21:
			offer("2.6", 90, "荷官")
		else:
			offer("1.7", 30)
	elif next.cards > previous.cards and previous.phase == "acting":
		if next.points > 21:
			offer("2.4", 90, "荷官")
		elif next.points == 21:
			offer("2.5", 90, "荷官")
		else:
			offer("2.2" if previous.points >= 17 else "2.1", 55)
	elif previous.phase == "acting" and changed_phase:
		offer("2.3", 45)
	elif next.phase == "revealing" and changed_phase:
		# Only public player/house results are eligible here; NPC hands remain hidden.
		var result: String = str(session.player.get("result", ""))
		var scene := "2.8" if result == "和" else ("10.1" if result in ["赢", "Blackjack"] else "10.2")
		offer(scene, 95, "荷官")
	elif next.phase in ["revealing", "result"]:
		for i in mini(session.npcs.size(), previous.revealed.size()):
			if next.revealed[i] and not previous.revealed[i]:
				var npc: Dictionary = session.npcs[i]
				var result: String = str(npc.get("result", ""))
				# Self reports only: the other character's reply often assumes a prior line.
				var scene := "4.8" if result == "和" else ("4.6" if result in ["赢", "Blackjack"] else "4.7")
				if npc.id == "shen" and result != "和":
					scene = "10.1" if result in ["赢", "Blackjack"] else "10.2"
				offer(scene, 25, NAMES[npc.id])
		if next.phase == "result" and changed_phase:
			if not offer_streak():
				random_opportunity()
	if changed_phase or next.cards != previous.cards:
		idle_done = false
		next.at = elapsed
	else:
		next.at = previous.at
	previous = next

func offer_streak() -> bool:
	var results: Array = session.seat_ledger.filter(func(entry): return entry.status == "settled")
	if results.size() < 2:
		return false
	var last_net := int(results[-1].get("net", 0))
	var run := 0
	for i in range(results.size() - 1, -1, -1):
		var net := int(results[i].get("net", 0))
		if (last_net > 0 and net > 0) or (last_net < 0 and net < 0):
			run += 1
		else:
			break
	var scene := ""
	if last_net > 0:
		scene = "5.3" if run == 5 else ("5.2" if run == 3 else ("5.1" if run == 2 else ""))
	elif last_net < 0:
		scene = "5.5" if run == 3 else ("5.4" if run == 2 else "")
	if scene != "":
		offer(scene, 40, "沈知夏" if last_net < 0 else "罗谦")
		return true
	return false

func offer(scene: String, priority: int, speaker := "") -> void:
	if not bank.sections.has(scene) or (count >= 4 and priority < 90):
		return
	var choices: Array = bank.sections[scene].lines.filter(func(line): return line.speaker in ["荷官", "罗谦", "沈知夏"] and (not npc_only or line.speaker != "荷官") and (speaker == "" or line.speaker == speaker) and line.text != last_text and line.text.length() <= 42)
	if choices.is_empty():
		return
	queue_line(choices[random.randi_range(0, choices.size() - 1)], priority)

func queue_line(line: Dictionary, priority: int) -> void:
	if elapsed - last_spoke >= 6.0 or (priority >= 90 and elapsed - last_spoke >= 1.8):
		pending.clear()
		play_line(line)
	elif pending.is_empty() or priority > int(pending.priority):
		pending = {"line": line, "priority": priority, "phase": category(session.phase), "round": session.completed_rounds}

func play_line(line: Dictionary) -> void:
	last_spoke = elapsed
	last_text = line.text
	last_speaker = line.speaker
	expires = elapsed + clampf(2.0 + line.text.length() * 0.08, 3.8, 5.4)
	count += 1
	spoken.emit(line.speaker, line.text)

func random_opportunity() -> void:
	if count >= 4 or random.randf() > 0.25 or not session.npcs.all(func(npc): return npc.get("revealed", false)):
		return
	var eligible: Array = []
	var weights := PackedFloat32Array()
	var all_cards: Array = session.player.cards.duplicate()
	for npc in session.npcs:
		all_cards.append_array(npc.cards)
	all_cards.append_array(session.dealer.cards)
	if all_cards.filter(func(card): return card.rank in ["J", "Q", "K"]).size() >= 3:
		eligible.append({"id": "C02", "speaker": "沈知夏"})
		weights.append(float(bank.events.C02.weight))
	if session.npcs.any(func(npc): return npc.cards.size() >= 2 and npc.cards[0].rank == npc.cards[1].rank):
		eligible.append({"id": "C04", "speaker": "罗谦"})
		weights.append(float(bank.events.C04.weight))
	if session.total(session.dealer.cards).points == 21 and session.npcs.all(func(npc): return session.total(npc.cards).points == 21):
		eligible.append({"id": "G02", "speaker": "罗谦"})
		weights.append(float(bank.events.G02.weight))
	if eligible.is_empty():
		return
	var chosen: Dictionary = eligible[random.rand_weighted(weights)]
	for line in bank.events[chosen.id].lines:
		if line.speaker == chosen.speaker:
			queue_line(line, 35)
			break
