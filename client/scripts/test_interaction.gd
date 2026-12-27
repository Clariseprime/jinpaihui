extends SceneTree


# Source-only, isolated lobby → table → lobby smoke test.
const App = preload("res://scripts/casino_app.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Table = preload("res://scripts/action_slice.gd")
var app: Control
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func expect(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL UI: " + message)

func click(node_name: String) -> void:
	var target := app.current.find_child(node_name, true, false) as Control
	if target == null:
		expect(false, "click target exists: " + node_name)
		return
	await process_frame
	var position := target.get_global_transform_with_canvas() * (target.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = position
	root.push_input(motion)
	var down := InputEventMouseButton.new()
	down.position = position
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down)
	await process_frame
	var up := InputEventMouseButton.new()
	up.position = position
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	root.push_input(up)
	await process_frame
	await process_frame
func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1672, 941)
	app = App.new()
	app.test_mode = true
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	await create_timer(.55).timeout
	expect(app.current is Lobby and not app.session.persistence, "starts in isolated lobby")
	var navigation: Button = app.current.find_child("Navigation0", true, false)
	var navigation_icon: TextureRect = navigation.find_child("ButtonContent", true, false)
	if navigation_icon == null:
		push_error("Missing artwork on the lobby navigation button")
		quit(1)
		return
	var original_bounds := navigation.get_global_rect()
	var hover := InputEventMouseMotion.new()
	hover.position = original_bounds.get_center()
	root.push_input(hover)
	await create_timer(.2).timeout
	expect(navigation_icon.scale.x > 1.04 and navigation.get_global_rect().is_equal_approx(original_bounds), "navigation hover animates art inside a fixed hit area")
	hover.position = Vector2(650, 720)
	root.push_input(hover)
	await create_timer(.2).timeout
	expect(navigation_icon.scale.is_equal_approx(Vector2.ONE), "navigation icon returns to its resting size")
	await click("GameEntry0")
	await create_timer(.45).timeout
	expect(app.current.game == "blackjack", "lobby opens blackjack difficulty menu")
	await click("Difficulty0")
	expect(app.current is Table, "newcomer table opens")
	app.session.enter_table()
	await click("Chip500")
	expect(app.session.draft_total() == 500 and app.session.balance == 12000, "chip input only previews")
	await click("UndoChip")
	expect(app.session.draft_total() == 0, "undo removes the chip")
	await click("Chip500")
	await click("ConfirmBet")
	expect(app.session.phase == "dealing" and app.session.balance == 11500, "click confirms paid round")
	await click("BackToLobby")
	var phase: String = app.session.phase
	app.session.tick(app.session.now + 86400)
	expect(app.current is Lobby and app.session.phase == phase and app.session.balance == 11500, "in-flight round pauses in lobby")
	await create_timer(.45).timeout
	await click("GameEntry0")
	expect(app.current is Table and app.session.phase == phase, "re-entering resumes existing round")
	app.open_settings("audio")
	await process_frame
	expect(is_instance_valid(app.modal) and app.modal.find_child("Sound_1", true, false) != null, "sound section exposes mute control")
	var mute: Button = app.modal.find_child("Sound_1", true, false)
	mute.pressed.emit()
	expect(app.session.muted, "mute setting responds")
	app.close_modal()
	expect(not is_instance_valid(app.modal), "settings close")
	expect(app.audio.samples.has("voice/double") and app.audio.samples.has("voice/super_double"), "configured audio samples load")
	app.queue_free()
	await process_frame
	print("PASS" if failures == 0 else "FAIL", " UI ", checks, " checks, failures=", failures)
	quit(0 if failures == 0 else 1)
