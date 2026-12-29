extends "res://scripts/screen_base.gd"

signal settings_requested
signal notice_requested(message: String)
signal return_requested
signal characters_requested
signal shop_requested
signal difficulty_requested(difficulty: String)
const TIERS := ["新手","中级","老手","顶富"]
const Tables := preload("res://scripts/table_tiers.gd")
var game := "doudizhu"
var session: Node
var cards: Array[Button] = []
var page_layer: Control
var entering := true
const MODES := ["经典", "不洗牌", "两副牌不洗牌", "暗牌", "天地癞子", "残局"]
var mode_buttons: Array[Button] = []
var selected_mode := 0
var section: Label
var preview: Control
var preview_title: Label

func _ready() -> void:
	stage=Control.new()
	stage.size=BASE
	stage.name="DoudizhuDifficultyComposition"
	add_child(stage)
	var room:=TextureRect.new()
	room.texture=preload("res://assets/lobby_room.png")
	room.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	room.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	place(room,"LoungeBackground",Rect2(0,0,1,1))
	var shader:=Shader.new()
	shader.code="shader_type canvas_item; void fragment(){vec2 p=TEXTURE_PIXEL_SIZE*5.0; vec4 c=texture(TEXTURE,UV)*0.4; c+=texture(TEXTURE,UV+vec2(p.x,0))*0.15; c+=texture(TEXTURE,UV-vec2(p.x,0))*0.15; c+=texture(TEXTURE,UV+vec2(0,p.y))*0.15; c+=texture(TEXTURE,UV-vec2(0,p.y))*0.15; COLOR=c*vec4(0.43,0.38,0.30,1.0);}"
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	room.material=mat
	preload("res://scripts/game_header.gd").home_button(self,func(): return_requested.emit(),stage)
	var mark:=TextureRect.new()
	mark.texture=preload("res://assets/doudizhu/difficulty_mark.svg") if game=="doudizhu" else load("res://assets/lobby_games/%s.png"%("highlow" if game=="dice" else game))
	mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.position=Vector2(598,24)
	mark.size=Vector2(128,98)
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(mark)
	heading("斗地主" if game=="doudizhu" else Tables.LABELS[game],Rect2(740,20,330,100),68)
	var landlord := game == "doudizhu"
	var shift := 149 if landlord else 0
	section = heading("经典 · 选择难度场" if landlord else "选择难度",Rect2(627+shift,127,420,55),32)
	if landlord: build_modes()
	for x in [508.0,1004.0]:
		var line:=ColorRect.new()
		line.position=Vector2(x+shift,157)
		line.size=Vector2(160,1)
		line.color=Color("b28939")
		line.mouse_filter=Control.MOUSE_FILTER_IGNORE
		stage.add_child(line)
	var atlas_source: Texture2D=preload("res://assets/doudizhu/difficulty_art_v1.png")
	var source_rects: Array[Rect2]=[Rect2(76,196,374,694),Rect2(456,196,376,694),Rect2(839,196,376,694),Rect2(1221,196,378,694)]
	for i in 4:
		var b:=Button.new()
		b.name="Difficulty"+str(i)
		var highest := int(session.identity_profile.current) if session != null else 3
		b.visible = i <= highest
		b.position=Vector2(126+i*365+(3-highest)*182.5,190)
		b.size=Vector2(374,690)
		b.scale=Vector2.ONE*0.88
		if landlord:
			var factor := 292.0 / 374.0 if highest == 3 else .88
			var stride := 374.0 * factor + 23
			b.scale = Vector2.ONE * factor
			b.position = Vector2(986 - (highest * stride + 374 * factor) * .5 + i * stride, 495 - 345 * factor)
		b.disabled=true
		b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		b.accessibility_name=TIERS[i]
		b.tooltip_text=TIERS[i]
		for state in ["normal","pressed","disabled"]: b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		for state in ["hover","focus"]:
			var box:=StyleBoxFlat.new()
			box.bg_color=Color.TRANSPARENT
			box.border_color=Color("ffe9a7")
			box.set_border_width_all(2)
			box.set_corner_radius_all(26)
			box.shadow_color=Color(0,0,0,0.25)
			box.shadow_size=4
			b.add_theme_stylebox_override(state,box)
		stage.add_child(b)
		var scene:=TextureRect.new()
		var atlas:=AtlasTexture.new()
		atlas.atlas=atlas_source if game=="doudizhu" else load("res://assets/table_tiers/%s_%d.png"%[game,i])
		var scale_source:=Vector2(atlas_source.get_width()/1672.0,atlas_source.get_height()/941.0)
		var crop:=source_rects[i].grow(-10)
		atlas.region=Rect2(crop.position*scale_source,crop.size*scale_source) if game=="doudizhu" else Rect2(Vector2.ZERO,atlas.atlas.get_size())
		atlas.filter_clip=true
		scene.texture=atlas
		scene.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scene.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var mask:=ShaderMaterial.new()
		mask.shader=preload("res://assets/doudizhu/menu_card_mask.gdshader")
		mask.set_shader_parameter("atlas_rect",Vector4(atlas.region.position.x/atlas.atlas.get_width(),atlas.region.position.y/atlas.atlas.get_height(),atlas.region.size.x/atlas.atlas.get_width(),atlas.region.size.y/atlas.atlas.get_height()))
		mask.set_shader_parameter("card_size",b.size)
		scene.material=mask
		b.add_child(scene)
		var title:=heading(TIERS[i],Rect2(25,542,300,91),54,b)
		title.name="DifficultyTitle"
		heading("›",Rect2(308,555,40,60),32,b)
		if game!="doudizhu": heading(Tables.description(game,i),Rect2(0,623,374,44),19,b)
		else:
			var dark=preload("res://scripts/doudizhu/dark_match.gd")
			var info:=heading("底分 %d · 准入 %d · 轮限 %d"%[dark.UNIT[i],dark.MINIMUM[i],dark.LIMIT[i]],Rect2(0,620,374,45),20,b)
			info.name="DarkCash"
			info.hide()
		var tier: String=TIERS[i]
		b.pressed.connect(func():
			if not entering and selected_mode < 4 and b.visible:
				difficulty_requested.emit(tier))
		b.button_down.connect(func(): hover(b, true, true))
		b.button_up.connect(func(): hover(b, b.is_hovered() or b.has_focus()))
		b.mouse_entered.connect(func(): hover(b,true,b.is_pressed()))
		b.mouse_exited.connect(func(): hover(b,b.has_focus()))
		b.focus_entered.connect(func(): hover(b,true))
		b.focus_exited.connect(func(): hover(b,b.is_hovered()))
		cards.append(b)
	page_layer=Control.new()
	page_layer.name="DifficultySlidingPage"
	page_layer.size=BASE
	page_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var page_children:=stage.get_children()
	stage.add_child(page_layer)
	for child in page_children:
		if child!=room: child.reparent(page_layer,false)
	for i in 4:
		cards[i].focus_neighbor_left=cards[maxi(0,i-1)].get_path()
		cards[i].focus_neighbor_right=cards[mini(3,i+1)].get_path()
	var navigation:=preload("res://scripts/bottom_navigation.gd").new()
	navigation.name="BottomNavigation"
	stage.add_child(navigation)
	navigation.item_requested.connect(func(index: int):
		if index==0: return_requested.emit()
		elif index==1: characters_requested.emit()
		elif index==3: shop_requested.emit()
		else: notice_requested.emit("临时入口，后续开放"))
	page_layer.position.x=BASE.x
	var entry:=create_tween()
	entry.tween_property(page_layer,"position:x",0.0,0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entry.tween_callback(func():
		entering=false
		for card in cards: card.disabled=selected_mode >= 4 or not card.visible)
	resized.connect(fit_safe_area)
	fit_safe_area()

func build_modes() -> void:
	heading("玩法",Rect2(28,127,294,55),32)
	for i in MODES.size():
		var tab := small_button("",Rect2(0,0,0,0), select_mode.bind(i))
		tab.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		tab.focus_entered.connect(func(): tab.self_modulate = Color(1.18,1.15,1.08))
		tab.focus_exited.connect(func(): tab.self_modulate = Color.WHITE)
		tab.name = "LandlordMode%d" % i
		tab.position = Vector2(29,199+i*101)
		tab.size = Vector2(294,91)
		tab.toggle_mode = true
		tab.button_pressed = i == 0
		tab.accessibility_name = MODES[i] + ("" if i < 4 else "，暂未开放")
		for state in ["normal","hover","pressed","hover_pressed"]:
			var active: bool = state in ["pressed","hover_pressed"]
			var strip := AtlasTexture.new()
			strip.atlas = preload("res://assets/activities/gala_sidetabs.png")
			strip.region = Rect2(20,105,1213,424) if active else Rect2(20,534,1213,406)
			strip.filter_clip = true
			var skin := StyleBoxTexture.new()
			skin.texture = strip
			skin.set_content_margin_all(0)
			tab.add_theme_stylebox_override(state,skin)
		var label := heading(MODES[i],Rect2(41,0,157,91),27 if i != 2 else 24,tab)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var note := heading("›" if i<4 else "未开放",Rect2(198,0,80,91),34 if i<4 else 18,tab)
		if i != 0: note.modulate = Color("dbc7c1")
		mode_buttons.append(tab)
	preview = Control.new()
	preview.name = "ModePreview"
	preview.position = Vector2(666,305)
	preview.size = Vector2(640,380)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(preview)
	var crest := TextureRect.new()
	crest.texture = preload("res://assets/doudizhu/difficulty_mark.svg")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.position = Vector2(208,0)
	crest.size = Vector2(224,174)
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(crest)
	preview_title = heading("",Rect2(0,181,640,90),52,preview)
	heading("暂未开放",Rect2(0,278,640,50),26,preview)
	preview.hide()

func select_mode(index: int) -> void:
	for i in mode_buttons.size():
		mode_buttons[i].set_pressed_no_signal(i == index)
	if selected_mode == index: return
	selected_mode = index
	section.text = MODES[index]+" · 选择难度场" if index < 4 else "玩法预告"
	preview.visible = index >= 4
	preview_title.text = MODES[index]
	if preview.visible: Motion.arrive(preview, Vector2(12,0))
	for i in cards.size():
		var card := cards[i]
		card.get_node("DarkCash").visible=index==3
		card.visible = index < 4 and (session == null or i <= int(session.identity_profile.current))
		card.disabled = entering or not card.visible
		if card.visible: Motion.arrive(card,Vector2(10,0))

func heading(value: String,rect: Rect2,fs: int,parent: Control=null) -> Label:
	var l:=Label.new()
	l.text=value
	l.position=rect.position
	l.size=rect.size
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font",font)
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_color_override("font_color",Color("ffe2a0"))
	l.add_theme_color_override("font_outline_color",Color("6a350b"))
	l.add_theme_constant_override("outline_size",1)
	l.add_theme_color_override("font_shadow_color",Color(0,0,0,0.7))
	l.add_theme_constant_override("shadow_offset_y",1)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	(parent if parent!=null else stage).add_child(l)
	return l

func hover(button: Button, on: bool, down := false) -> void:
	# Animate the artwork without changing the scaled hit area.
	if button.disabled: return
	var motion := Motion.tween(button, "hover_motion").set_parallel()
	var y := 2.0 if down else (-4.0 if on else 0.0)
	var duration := .06 if down else .13
	for layer in button.get_children():
		if not layer is Control: continue
		if not layer.has_meta("origin_y"): layer.set_meta("origin_y",layer.position.y)
		motion.tween_property(layer, "position:y", float(layer.get_meta("origin_y"))+y, duration)
	motion.tween_property(button,"modulate",Color(.87,.84,.80) if down else Color.WHITE,duration)
