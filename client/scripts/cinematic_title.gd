extends "res://scripts/intro_screen.gd"
var phase := "brand"
const NOTICE_SECONDS := .7
var notice: Control
var notice_started_usec := 0
var notice_elapsed_usec := 0
var notice_frozen := false
var sequence: Tween
var brand: Control
var title: Control
var enter_button: Button
var name_screen: Control
var pulse: Tween

func _ready() -> void:
	var room := build_room()
	room.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if session.graphics_quality != "low":
		var camera_material := ShaderMaterial.new()
		camera_material.shader = preload("res://assets/ui/title_pan.gdshader")
		room.material = camera_material
	overlay("TitleVignette", preload("res://assets/ui/title_vignette.gdshader"))
	if session.graphics_quality != "low":
		overlay("TitleAmbientLight", preload("res://assets/ui/title_beam.gdshader"))
	enter_button = hit_area("TitleEnter",Rect2(0,0,1,1),start_game)
	for state in ["normal","hover","pressed","focus"]:
		enter_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	enter_button.set_meta("hover_scale",1.0)
	enter_button.set_meta("press_scale",1.0)
	enter_button.accessibility_name = "进入金牌会"
	title = group("CinematicTitleContent")
	title.modulate.a = 0
	text_in("金 牌 会",Rect2(.42,.31,.52,.18),106,Color("f0d29b"),title)
	text_in("J I N   P A I   H U I",Rect2(.45,.49,.46,.045),22,Color("ba9557"),title)
	line_between(Vector2(.57,.57),Vector2(.79,.57),Color("9e7941"),1.0)
	stage.get_child(-1).reparent(title,false)
	var prompt := text_in("按任意键进入",Rect2(.48,.69,.40,.05),28,Color("fff0d8"),title)
	prompt.name = "TitlePressAnyKey"
	var welcome := "欢迎回来，%s" % str(session.player_profile.get("nickname","玩家")) if session.player_profile.get("welcome_complete",false) else "你的故事，从这一席开始"
	var note := text_in(welcome,Rect2(.47,.79,.42,.035),19,Color("b9a98e"),title)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text_in(preload("res://scripts/release_info.gd").version(),Rect2(.87,.95,.09,.022),15,Color("8c795d"),title)
	pulse = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(prompt,"modulate:a",.85,2.2)
	pulse.tween_property(prompt,"modulate:a",1.0,2.2)
	brand = group("BrandPresentation")
	var black := ColorRect.new()
	black.color = Color("050706")
	place(black,"BrandBlack",Rect2(0,0,1,1),brand)
	var artwork := group("BrandArtwork")
	artwork.reparent(brand, false)
	var lighting := ColorRect.new()
	var foil := ShaderMaterial.new()
	foil.shader = preload("res://assets/ui/opening_brand.gdshader")
	lighting.material = foil
	place(lighting,"BrandLighting",Rect2(0,0,1,1),artwork)
	for i in [-1, 1, 0]:
		var card := TextureRect.new()
		card.texture = preload("res://assets/doudizhu/card_back_lake.png")
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		place(card,"BrandCard%d" % (i + 1),Rect2(.45+i*.04,.218+absf(i)*.021,.10,.249),artwork)
		card.pivot_offset = card.size * .5
		card.rotation = i * .25
		card.modulate = Color.WHITE if i == 0 else Color(.63,.60,.48)
	text_in("金 牌 会",Rect2(.25,.477,.50,.133),88,Color("f4d9a5"),artwork)
	text_in("J I N   P A I   H U I",Rect2(.25,.642,.50,.039),19,Color("bc995d"),artwork)
	notice = group("MandatoryOpeningNotice")
	notice.hide()
	var notice_black := ColorRect.new()
	notice_black.color = Color.BLACK
	place(notice_black,"NoticeBlack",Rect2(0,0,1,1),notice)
	var notice_text := FileAccess.get_file_as_string("res://assets/splash_notice_zh.txt")
	var pixels := 20
	while pixels > 10 and font.get_multiline_string_size(notice_text,HORIZONTAL_ALIGNMENT_LEFT,BASE.x-64,pixels).y > BASE.y-48:
		pixels -= 1
	var copy := Label.new()
	copy.name = "OpeningNoticeText"
	copy.text = notice_text
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_theme_font_override("font",font)
	copy.add_theme_font_size_override("font_size",pixels)
	copy.add_theme_color_override("font_color",Color.WHITE)
	copy.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	copy.add_theme_constant_override("line_spacing",0)
	place(copy,"OpeningNoticeText",Rect2(32.0/BASE.x,24.0/BASE.y,(BASE.x-64)/BASE.x,(BASE.y-48)/BASE.y),notice)
	resized.connect(fit_safe_area)
	fit_safe_area()
	artwork.modulate.a = 0
	sequence = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.tween_property(artwork,"modulate:a",1.0,.65)
	sequence.tween_interval(1.25)
	sequence.tween_property(artwork,"modulate:a",0.0,.75)
	sequence.tween_callback(finish_intro)

func _process(_delta: float) -> void:
	if phase == "notice" and not notice_frozen and notice_started_usec > 0 and Time.get_ticks_usec() - notice_started_usec >= int(NOTICE_SECONDS * 1000000):
		finish_notice()

func finish_notice() -> void:
	if phase != "notice": return
	if notice_started_usec == 0 or Time.get_ticks_usec() - notice_started_usec < int(NOTICE_SECONDS * 1000000): return
	notice_elapsed_usec = Time.get_ticks_usec() - notice_started_usec
	notice.hide()
	phase = "title"
	create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).tween_property(title,"modulate:a",1.0,.65)
	print("OPENING_NOTICE elapsed_usec=",notice_elapsed_usec," skippable=false")

func finish_intro() -> void:
	if phase != "brand": return
	if sequence != null and sequence.is_running() and sequence.get_total_elapsed_time() < 2.64: return
	brand.hide()
	notice.show()
	phase = "notice"
	if DisplayServer.get_name() == "headless":
		notice_started_usec = Time.get_ticks_usec()
	else:
		RenderingServer.frame_post_draw.connect(func(): notice_started_usec = Time.get_ticks_usec(),CONNECT_ONE_SHOT)

func _unhandled_input(event: InputEvent) -> void:
	if phase == "title" and event is InputEventKey and event.pressed and not event.echo and not event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		start_game()

func start_game() -> void:
	if phase != "title": return
	phase = "entering"
	enter_button.disabled = true
	if session.player_profile.get("welcome_complete",false):
		completed.emit()
		return
	var fade := ColorRect.new()
	fade.color = Color("050706")
	place(fade,"NameTransition",Rect2(0,0,1,1))
	fade.modulate.a = 0
	var transition := create_tween()
	transition.tween_property(fade,"modulate:a",1.0,.25)
	transition.tween_callback(func():
		name_screen = preload("res://scripts/welcome_screen.gd").new()
		name_screen.session = session
		name_screen.review_mode = review_mode
		name_screen.start_in_name = true
		name_screen.name = "FirstNameWelcome"
		name_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		name_screen.completed.connect(completed.emit)
		add_child(name_screen)
		phase = "name"
		fade.queue_free())
