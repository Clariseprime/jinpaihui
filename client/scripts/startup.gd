extends Control

const GAME_SCENE := "res://scenes/casino_app.tscn"
# Preload only existing dependencies of the app. Keep the heaviest groups on separate frames.
const LOAD_STAGES := [
	"screen_base", "club_actor", "character_screen", "lobby", "action_slice",
	"dice_screen", "doudizhu_screen", "slots_screen", "player_screen", "shop_screen",
	"finance_screen", "activity_overlay", "daily_tasks_overlay", "settings_screen", "casino_app"
]

func _ready() -> void:
	var start := Time.get_ticks_msec()
	var review := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--review="):
			review = true
	# Never fall through to a persistent session on a failed review launch.
	var target_scene := GAME_SCENE
	if review:
		target_scene = "res://tests/club_review.tscn"
		if not ResourceLoader.exists(target_scene):
			get_tree().quit(1)
			return
	var window := get_window()
	window.title = "金牌会"
	if OS.has_feature("android"):
		window.mode = Window.MODE_FULLSCREEN
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	elif not review and DisplayServer.get_name() != "headless":
		window.unfocusable = false
		window.mode = Window.MODE_WINDOWED
		window.grab_focus.call_deferred()

	var background := ColorRect.new()
	background.color = Color("07100c")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/GoldCardClub.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	icon.set_anchors_and_offsets_preset(PRESET_CENTER)
	icon.offset_left = -128
	icon.offset_top = -128
	icon.offset_right = 128
	icon.offset_bottom = 128
	var progress_bar := build_progress_bar()

	# Draw the brand first. Warm up independent screens in dependency order on
	# the main thread so their imported textures survive until scene assembly.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if review:
		print("STARTUP branded_frame_ms=", Time.get_ticks_msec() - start)
	var resources: Array[Resource] = []
	for screen in LOAD_STAGES:
		var script := load("res://scripts/%s.gd" % screen)
		if not script is Script or not script.can_instantiate():
			show_load_error()
			return
		resources.append(script)
		progress_bar.value = float(resources.size()) / (LOAD_STAGES.size() + 1)
		await get_tree().process_frame
	var scene := load(target_scene) as PackedScene
	if scene == null:
		show_load_error()
		return
	if DisplayServer.get_name() != "headless":
		var finish := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		var remaining := progress_bar.max_value - progress_bar.value
		finish.tween_property(progress_bar, "value", progress_bar.max_value, lerpf(0.12, 0.46, remaining))
		await finish.finished
		await RenderingServer.frame_post_draw
	else:
		progress_bar.value = progress_bar.max_value
	if get_tree().change_scene_to_packed(scene) != OK:
		show_load_error()
		return
	if review:
		print("STARTUP game_scene_ms=", Time.get_ticks_msec() - start)

func build_progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = "StartupProgress"
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.accessibility_name = "游戏加载进度"
	var track := StyleBoxFlat.new()
	track.bg_color = Color("153229")
	track.border_color = Color("5a5438")
	track.set_border_width_all(1)
	track.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("cfad70")
	fill.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", fill)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(PRESET_CENTER)
	bar.offset_left = -144.0
	bar.offset_right = 144.0
	bar.offset_top = 153.0
	bar.offset_bottom = 162.0
	var percentage := Label.new()
	percentage.name = "StartupPercentage"
	percentage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	percentage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	percentage.add_theme_color_override("font_color", Color("e1c893"))
	percentage.add_theme_font_size_override("font_size", 19)
	add_child(percentage)
	percentage.set_anchors_and_offsets_preset(PRESET_CENTER)
	percentage.offset_left = -60.0
	percentage.offset_right = 60.0
	percentage.offset_top = 173.0
	percentage.offset_bottom = 202.0
	percentage.text = "0%"
	bar.value_changed.connect(func(value: float):
		percentage.text = "%d%%" % floori(value * 100.0)
	)
	return bar

func show_load_error() -> void:
	var message := Label.new()
	message.text = "Unable to load GoldCardClub. Please restart."
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(message)
	message.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	message.position.y -= 80.0
	push_error("GoldCardClub startup could not load its main scene.")
