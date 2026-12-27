extends "res://scripts/intro_screen.gd"
var start_in_name := false
var phase := "intro"
var sequence: Tween
var logo: Control
var arrival: Control
var form: Control
var hostess: TextureRect
var dialogue: Label
var speaker: Label
var name_edit: LineEdit
var confirm_button: Button
var skip_button: Button
var error_label: Label
var greeting: Label
var busy := false
var mobile_layout := OS.has_feature("android")
var background: TextureRect

func _ready() -> void:
	background = build_room()
	background.position = -BASE * .035
	background.size = BASE * 1.07
	background.modulate = Color(.48,.44,.37)
	if session.graphics_quality != "low" and not mobile_layout:
		Motion.tween(background,"welcome_pan").tween_property(background,"position",-BASE * .012,14.0)
		build_dust()
	overlay("WelcomeShade", preload("res://assets/ui/welcome_shade.gdshader"))
	if session.graphics_quality != "low":
		overlay("WelcomeSoftKeyLight", preload("res://assets/ui/welcome_key.gdshader"))
	hostess = TextureRect.new()
	hostess.texture = preload("res://assets/hostess_clean.png")
	hostess.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hostess.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(hostess,"WelcomeHostess",Rect2(.09,.08,.37,.88) if mobile_layout else Rect2(.105,.13,.38,.80))
	hostess.visible = false
	var top := ColorRect.new()
	top.color = Color("080d0b")
	place(top,"WelcomeTopLetterbox",Rect2(0,0,1,.046 if mobile_layout else .075))
	var bottom := ColorRect.new()
	bottom.color = Color("080d0b")
	place(bottom,"WelcomeBottomLetterbox",Rect2(0,.964,1,.036) if mobile_layout else Rect2(0,.925,1,.075))
	label("金 牌 会",Rect2(.05,.024,.13,.03),20,Color("c6a16a"))
	if not mobile_layout:
		label("一席相逢，欢迎入座",Rect2(.71,.947,.24,.025),16,Color("a68d67"))
	logo = group("WelcomeLogo")
	logo.pivot_offset = BASE * .5
	logo.scale = Vector2(.96,.96)
	Motion.enter(logo)
	Motion.tween(logo,"welcome_logo_push").tween_property(logo,"scale",Vector2.ONE,2.0)
	text_in("金 牌 会",Rect2(.20,.32,.60,.19),108,Color("f5ddb0"),logo)
	text_in("J I N   P A I   H U I",Rect2(.25,.53,.50,.04),22,Color("bd985c"),logo)
	text_in("今夜，为你留一席",Rect2(.25,.63,.50,.05),28,Color("e2cfac"),logo)
	line_between(Vector2(.39,.60),Vector2(.61,.60),Color("a17c40"),1.0)
	stage.get_child(-1).reparent(logo,false)
	arrival = group("WelcomeArrival")
	text_in("一场相逢\n从你的名字开始",Rect2(.52,.31,.40,.22),52,Color("f5ddb0"),arrival)
	text_in("欢迎来到金牌会",Rect2(.53,.57,.37,.05),26,Color("cbb48f"),arrival)
	arrival.visible = false
	form = group("WelcomeNameForm")
	text_in("初 次 相 逢",Rect2(.53,.235,.37,.04),21,Color("ba975d"),form)
	greeting = text_in("先认识一下你",Rect2(.51,.29,.41,.100) if mobile_layout else Rect2(.51,.31,.41,.085),56 if mobile_layout else 42,Color("ffe4b5"),form)
	text_in("这个名字，将陪伴你的每一次入座。",Rect2(.51,.410,.41,.055) if mobile_layout else Rect2(.52,.415,.39,.04),27 if mobile_layout else 21,Color("c5b89e"),form)
	name_edit = LineEdit.new()
	preload("res://scripts/ui_motion.gd").bind_field(name_edit)
	name_edit.placeholder_text = "输入你的昵称"
	name_edit.max_length = 12
	name_edit.add_theme_font_override("font",font)
	name_edit.add_theme_font_size_override("font_size",39 if mobile_layout else 30)
	name_edit.add_theme_color_override("font_color",Color("ffe6ba"))
	name_edit.add_theme_color_override("font_placeholder_color",Color("958a72"))
	name_edit.add_theme_color_override("caret_color",Color("ffda8b"))
	for state in ["normal","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(.025,.065,.05,.88)
		style.border_color = Color("dfbe7c") if state == "focus" else Color("7c6640")
		style.set_border_width_all(1)
		style.set_corner_radius_all(7)
		style.content_margin_left = 22
		style.content_margin_right = 22
		name_edit.add_theme_stylebox_override(state,style)
	place(name_edit,"WelcomeNameInput",Rect2(.51,.50,.41,.105) if mobile_layout else Rect2(.53,.50,.37,.075),form)
	name_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	name_edit.accessibility_name = "游戏内名字，1至12个字符"
	name_edit.text_changed.connect(func(value: String):
		confirm_button.disabled = not session.Profile.valid_nickname(value.strip_edges())
		error_label.text = "")
	name_edit.text_submitted.connect(func(_value: String): submit_name())
	text_in("游戏内昵称 · 1—12个字符",Rect2(.53,.613,.37,.035) if mobile_layout else Rect2(.53,.59,.37,.03),23 if mobile_layout else 18,Color("a99b80"),form)
	error_label = text_in("",Rect2(.51,.635,.41,.05),19,Color("f2b1a1"),form)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm_button = small_button("确认昵称 · 入座",Rect2(.53,.731,.37,.103) if mobile_layout else Rect2(.57,.715,.29,.072),submit_name,form)
	confirm_button.name = "WelcomeConfirmName"
	if mobile_layout:
		confirm_button.add_theme_font_size_override("font_size", 33)
	confirm_button.disabled = true
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("173f31") if state != "disabled" else Color("232a23")
		style.border_color = Color("e1bd77") if state in ["hover","focus"] else Color("8b734e")
		style.set_border_width_all(1)
		style.set_corner_radius_all(9)
		style.shadow_color = Color(0,0,0,.25)
		style.shadow_size = 5
		confirm_button.add_theme_stylebox_override(state,style)
	form.visible = false
	speaker = label("荷 官",Rect2(.365,.16,.18,.025),16,Color("ba975d"))
	speaker.visible = false
	dialogue = label("",Rect2(.365,.185,.18,.12),22,Color("ffebc8"))
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skip_button = small_button("跳过片头  ›",Rect2(.835,.024,.12,.038),finish_intro)
	skip_button.name = "WelcomeSkipIntro"
	skip_button.add_theme_font_size_override("font_size",18)
	for state in ["normal","hover","pressed","focus"]:
		skip_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	resized.connect(fit_safe_area)
	fit_safe_area()
	if start_in_name:
		finish_intro()
		return
	sequence = create_tween()
	sequence.tween_interval(2.1)
	sequence.tween_property(logo,"modulate:a",0.0,.4)
	sequence.tween_callback(show_arrival)
	sequence.tween_interval(1.8)
	sequence.tween_property(arrival,"modulate:a",0.0,.35)
	sequence.tween_callback(finish_intro)

func fit_safe_area() -> void:
	if not mobile_layout or size.x <= 0.0 or size.y <= 0.0 or size.aspect() < BASE.aspect() - 0.01:
		super.fit_safe_area()
		return
	var factor := size.y / BASE.y
	stage.size = size / factor
	stage.scale = Vector2.ONE * factor
	stage.position = Vector2.ZERO
	for layer in [logo, arrival, form]:
		layer.size = stage.size
	logo.pivot_offset = stage.size * 0.5
	background.position = -stage.size * 0.025
	background.size = stage.size * 1.05

func build_dust() -> void:
	var dust := CPUParticles2D.new()
	dust.name = "WelcomeDust"
	dust.position = BASE * .5
	dust.amount = 24
	dust.lifetime = 15
	dust.preprocess = 8
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(820,380)
	dust.direction = Vector2(-.3,-1)
	dust.spread = 20
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 3
	dust.initial_velocity_max = 9
	dust.scale_amount_min = .65
	dust.scale_amount_max = 1.5
	dust.color = Color(1,.77,.38,.32)
	var texture := GradientTexture2D.new()
	texture.width = 12
	texture.height = 12
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5,.5)
	texture.fill_to = Vector2(1,.5)
	var gradient := Gradient.new()
	gradient.set_color(0,Color.WHITE)
	gradient.set_color(1,Color.TRANSPARENT)
	texture.gradient = gradient
	dust.texture = texture
	stage.add_child(dust)

func show_arrival() -> void:
	logo.visible = false
	hostess.visible = true
	Motion.enter(hostess)
	arrival.visible = true
	Motion.enter(arrival)

func finish_intro() -> void:
	if phase != "intro": return
	if sequence != null and sequence.is_valid(): sequence.kill()
	logo.visible = false
	arrival.visible = false
	hostess.visible = true
	skip_button.visible = false
	if session.player_profile.get("welcome_complete",false):
		phase = "returning"
		arrival.visible = true
		for child in arrival.get_children(): child.hide()
		text_in("欢迎回来，%s" % str(session.player_profile.get("nickname","玩家")),Rect2(.50,.36,.43,.13),42,Color("f5ddb0"),arrival)
		Motion.enter(arrival)
		var transition := create_tween()
		transition.tween_interval(.85)
		transition.tween_callback(completed.emit)
		return
	phase = "name"
	speaker.visible = true
	form.visible = true
	Motion.enter(form)
	dialogue.text = "欢迎来到金牌会。\n请告诉我你的名字。"
	dialogue.visible_characters = 0
	Motion.tween(dialogue,"welcome_words").tween_property(dialogue,"visible_characters",dialogue.text.length(),.75)
	if not review_mode and not mobile_layout: name_edit.grab_focus.call_deferred()

func submit_name() -> void:
	if phase != "name" or busy or confirm_button.disabled: return
	busy = true
	confirm_button.disabled = true
	var failure: String = session.complete_welcome(name_edit.text)
	if not failure.is_empty():
		error_label.text = failure
		busy = false
		confirm_button.disabled = false
		return
	phase = "greeting"
	name_edit.editable = false
	confirm_button.hide()
	greeting.text = "很高兴认识你，%s" % str(session.player_profile.nickname)
	greeting.add_theme_font_size_override("font_size",32)
	dialogue.text = "欢迎你，%s。\n请随我入座。" % str(session.player_profile.nickname)
	dialogue.visible_characters = -1
	var transition := create_tween()
	transition.tween_interval(1.2)
	transition.tween_callback(completed.emit)
