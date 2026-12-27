extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Dice = preload("res://scripts/dice_session.gd")
const Slots = preload("res://scripts/slots_session.gd")
const Graphics = preload("res://scripts/graphics_quality.gd")
var failures := []

func check(ok: bool, case_name: String) -> void:
	if not ok:
		failures.append(case_name)

func _initialize() -> void:
	var w := Wallet.new()
	w.persistence = false
	w.now = 1800000000
	w.enter_table()
	var data: Dictionary = JSON.parse_string(JSON.stringify(w.snapshot()))
	check(w.restore(data), "control")
	for field in ["slots_pending", "slots_last"]:
		var copy := data.duplicate(true)
		copy[field] = Slots.evaluate([0,1,2],100,0)
		for stake in [100,100.0,100.5,-100,9999999]:
			copy[field].stake = stake
			check(w.restore(copy) == (stake == 100), field + str(stake))
	var d := Dice.new()
	d.wallet = w
	w.balance = 9007199254740891
	w.dice_state = {"id":"check","status":"pending","choice":"small","stake":100,"faces":[1,2,3,4],"returned":200,"net":100,"npcs":[{"id":"luo","choice":"small","stake":100},{"id":"shen","choice":"big","stake":100}],"at":1800000000,"tier":0}
	check(Dice.valid_state(w.dice_state) and d.settle() and not d.settle(), "settlement")
	check(d.result.net == 0 and w.player_profile.games.dice.draws == 1 and w.player_profile.games.dice.losses == 0, "capped net")
	var btn := Button.new()
	for state in ["normal","pressed","disabled","focus"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color.RED
		btn.add_theme_stylebox_override(state,skin)
		Graphics.apply(btn,{})
		var replacement := StyleBoxFlat.new()
		replacement.bg_color = Color.GREEN
		btn.add_theme_stylebox_override(state,replacement)
		Graphics.apply(btn,{"msaa":0})
		check(btn.get_theme_stylebox(state).bg_color == Color.GREEN, state)
		check(replacement.anti_aliasing, "shared " + state)
	btn.free()
	check(d.ledger.size() == 1 and d.seat_net == 0, "single receipt")
	d.clear_ledger()
	check(d.ledger.is_empty() and d.seat_net == 0, "reset")
	var timer := Wallet.new()
	timer.persistence = false
	timer.enter_table()
	timer.advance_clock(1800000000, 1000000)
	timer.add_chip(100)
	check(timer.confirm_bet(), "clock stake")
	timer.advance_clock(1799996400, 1300000)
	check(timer.deal_pass == 0, "clock rollback")
	timer.advance_clock(1800003600, 1500000)
	check(timer.deal_pass == 0, "clock jump")
	timer.advance_clock(1800003600.3, 1800000)
	check(timer.deal_pass == 1, "elapsed deal")
	timer.free()
	var path := OS.get_environment("TEMP").path_join("JPH_snapshot_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not path.is_absolute_path():
		path = "user://" + path.get_file()
	check(Wallet.write_snapshot(path, {"round":1}), "save initial")
	check(Wallet.write_snapshot(path, {"round":2}), "save rotate")
	check(JSON.parse_string(FileAccess.get_file_as_string(path)).round == 2, "current snapshot")
	check(JSON.parse_string(FileAccess.get_file_as_string(path + ".bak")).round == 1, "backup snapshot")
	d.free()
	w.free()
	print("AUDIT ", "PASS" if failures.is_empty() else str(failures))
	quit(0 if failures.is_empty() else 1)
