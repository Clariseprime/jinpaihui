extends "res://scripts/screen_base.gd"

const Atlas := preload("res://scripts/ui_atlas.gd")
var motions := preload("res://scripts/ui_motion_group.gd").new()
const ART = preload("res://assets/doudizhu/ui_atlas_v4.svg")
const SKIN = preload("res://assets/doudizhu/ui_skin_v7.png")
const SKIN_REGIONS := {
	Vector2(0,0):Rect2(31,128,344,118),Vector2(0,104):Rect2(411,128,343,119),
	Vector2(248,0):Rect2(818,691,268,299),Vector2(488,0):Rect2(433,371,300,264),
	Vector2(568,0):Rect2(841,396,232,222),Vector2(648,0):Rect2(87,393,234,234),
	Vector2(744,0):Rect2(1211,388,242,248),Vector2(808,0):Rect2(69,711,269,252),
	Vector2(920,0):Rect2(477,697,208,283)
}
const BID_Y := 557.0
const LAKE_AMBER = preload("res://assets/doudizhu/lake_amber.svg")
const LAKE_SLATE = preload("res://assets/doudizhu/lake_slate.svg")
func flat_panel(rect: Rect2, fill: Color, radius: int = 0) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", box)
	stage.add_child(p)
	return p

func apply_seat_fade(item: CanvasItem, background: bool, from_right: bool) -> void:
	if not background:
		item.modulate.a = 0.62
		return
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/ui/landlord_fade.gdshader")
	material.set_shader_parameter("reverse", from_right)
	item.material = material

func add_edge_fade(top: bool) -> void:
	var shade:=ColorRect.new()
	shade.name="TopEdgeFade" if top else "BottomEdgeFade"
	shade.position=Vector2(0,0 if top else 835)
	shade.size=Vector2(1672,108)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/ui/landlord_fade.gdshader")
	material.set_shader_parameter("vertical", true)
	material.set_shader_parameter("reverse", top)
	shade.material = material
	stage.add_child(shade)

func text_at(value: String, rect: Rect2, fs: int, ink: Color = Color.WHITE, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = value
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Typography.REGULAR if fs <= 21 else font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", ink)
	(parent if parent != null else stage).add_child(l)
	return l

func art_region(rect: Rect2) -> AtlasTexture:
	if SKIN_REGIONS.has(rect.position):
		return skin_region(SKIN_REGIONS[rect.position])
	return Atlas.tile(ART, rect)

func skin_region(rect: Rect2) -> AtlasTexture:
	return Atlas.tile(SKIN, rect)

func art_at(region: Rect2, rect: Rect2, parent: Control = null) -> TextureRect:
	var image := TextureRect.new()
	image.texture = art_region(region)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.position = rect.position
	image.size = rect.size
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else stage).add_child(image)
	return image

func icon_button(caption: String, rect: Rect2, region: Rect2, callback: Callable, id: String) -> Button:
	var b := Motion.StableButton.new()
	b.position = rect.position
	b.size = rect.size
	b.name = id
	b.tooltip_text = caption
	b.accessibility_name = caption
	for state in ["normal","pressed","focus","disabled"]: b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.8,0.9,1.0,0.10)
	hover.set_corner_radius_all(10)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("focus", Styles.button_skin("focus"))
	stage.add_child(b)
	var icon_height := 44.0
	art_at(region,Rect2((rect.size.x-44)/2,5,44,icon_height),b)
	if not caption.is_empty():
		text_at(caption,Rect2(0,52,rect.size.x,24),17,Color("e8ebfa"),b)
	b.pressed.connect(callback)
	bind_feedback(b)
	return b

func bind_feedback(button: Button) -> void:
	button.set_meta("quiet_click", true)
	button.set_meta("press_scale", .975)
	Motion.bind_button(button)

func game_button(caption: String, rect: Rect2, callback: Callable, id: String, primary: bool = false, fs: int = 30) -> Button:
	var b := Motion.StableButton.new()
	b.name = id
	b.text = caption
	var action := id in ["Pass","Hint","Play","Bid0","Bid1"] or id.begins_with("DoubleChoice")
	if id == "StartRound":
		rect = Rect2(754,562,164,60)
		fs = 26
	elif action:
		fs = 22 if id.begins_with("DoubleChoice") else 25
		rect.size = Vector2(168 if id.begins_with("DoubleChoice") else 128, 56)
		if id.begins_with("Bid"):
			rect.position = Vector2(664 if primary else 880, BID_Y)
		elif id.begins_with("DoubleChoice"):
			rect.position = Vector2(566 + ["DoubleChoice1","DoubleChoice2","DoubleChoice4"].find(id) * 186, BID_Y)
		else:
			rect.position.x = 626 + ["Pass","Hint","Play"].find(id) * 146
			rect.size.y = 52
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", Color("fff5d7") if id=="StartRound" else Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("c1c9d5"))
	b.add_theme_color_override("font_outline_color", Color("8d4318") if id=="StartRound" else (Color("683d26") if id in ["Bid0","Bid1"] or id.begins_with("DoubleChoice") else Color("263653")))
	b.add_theme_constant_override("outline_size", 2)
	b.add_theme_color_override("font_shadow_color",Color(0.34,0.15,0.05,0.88) if id=="StartRound" else Color(0.03,0.05,0.09,0.86))
	b.add_theme_constant_override("shadow_offset_y",2)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		if state == "focus":
			b.add_theme_stylebox_override(state, Styles.button_skin(state))
			continue
		if action or id == "StartRound":
			var affirmative:=id in ["Play","StartRound","Bid1","DoubleChoice2","DoubleChoice4"]
			var skin:=StyleBoxTexture.new()
			skin.texture = LAKE_AMBER if affirmative else LAKE_SLATE
			for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
				b.add_theme_color_override(key, Color.WHITE)
			b.add_theme_color_override("font_outline_color",Color("c55b0e") if affirmative else Color("4059b6"))
			b.add_theme_constant_override("outline_size", 4)
			b.add_theme_constant_override("shadow_offset_y",1)
			for side in [SIDE_LEFT, SIDE_RIGHT]:
				skin.set_texture_margin(side, 29)
			skin.content_margin_left=0; skin.content_margin_right=0
			skin.content_margin_top=0; skin.content_margin_bottom=4
			if state in ["hover","focus"]: skin.modulate_color=Color(1.06,1.06,1.06)
			if state=="pressed": skin.modulate_color=Color(0.88,0.88,0.95)
			if state=="disabled": skin.modulate_color=Color(0.65,0.65,0.70,0.75)
			b.add_theme_stylebox_override(state,skin)
			continue
		if not primary or state=="disabled":
			var quiet:=StyleBoxFlat.new()
			quiet.bg_color=Color("445b98") if id!="Hint" else Color("35496f")
			if state in ["hover","focus"]: quiet.bg_color=quiet.bg_color.lightened(0.12)
			if state=="pressed": quiet.bg_color=quiet.bg_color.darkened(0.12)
			if state=="disabled": quiet.bg_color=Color("41475b")
			quiet.border_color=Color(0.72,0.79,0.94,0.32)
			quiet.set_border_width_all(1)
			quiet.set_corner_radius_all(22)
			b.add_theme_stylebox_override(state,quiet)
			continue
		var box := StyleBoxTexture.new()
		box.texture = art_region(Rect2(0,104 if primary else 0,224,96))
		if state=="disabled": box.texture=skin_region(Rect2(789,128,345,119))
		box.texture_margin_left = 0
		box.texture_margin_right = 0
		box.texture_margin_top = 0
		box.texture_margin_bottom = 0
		box.content_margin_top = 0
		box.content_margin_bottom = 2
		box.content_margin_left = 0
		box.content_margin_right = 0
		if state in ["hover","focus"]: box.modulate_color = Color(1.07,1.07,1.07)
		if state == "pressed": box.modulate_color = Color(0.87,0.87,0.94)
		if state == "disabled": box.modulate_color = Color(0.72,0.72,0.78,0.85)
		b.add_theme_stylebox_override(state, box)
	stage.add_child(b)
	b.pressed.connect(callback)
	b.button_down.connect(func():
		if get_parent().get("audio") != null: get_parent().audio.play("ui"))
	bind_feedback(b)
	return b

func track_motion(motion: Tween) -> void:
	motions.track(motion)

func _exit_tree() -> void:
	motions.clear()
