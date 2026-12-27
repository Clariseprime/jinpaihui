extends "res://scripts/landlord_controls.gd"

signal settings_requested
signal notice_requested(message: String)
signal return_requested
signal counter_requested
const Card = preload("res://scripts/doudizhu_card.gd")
const Flight=preload("res://scripts/ddz_card_motion.gd")
var closing_hand:=false
var shortest_hand:=99
const HAND_CARD_SIZE := Vector2(124,184)
const DEAL_PILE_CENTER := Vector2(836,493)
const DEAL_PILE_SIZE := Vector2(74,110)
const Cards = preload("res://scripts/doudizhu/cards.gd")
const Rules = preload("res://scripts/doudizhu/rules.gd")
const Config = preload("res://scripts/doudizhu_config.gd")
var session: Node
var model: Node
var selected: Array = []
var hand_layer: Control
var public_layer: Control
var hand_key := ""
var counter_labels: Array = []
var opening_imprint: TextureRect
var npc_portraits: Array[TextureRect] = []
var npc_name_labels: Array[Label] = []
const CASH_ICON = preload("res://assets/ui/currency_cash_v2.png")
var wallet_icon: TextureRect
var final_bid_feedback: Dictionary = {}
var final_double_seat := -1
var landlord_reveal_active := false
var npc_sockets: Array[Control] = []
var npc_nodes: Array[Array] = []
var seat_counts: Array = []
var seat_count_backs: Array[TextureRect] = []
var role_labels: Array = []
var double_badges: Array[Panel] = []
var bid_buttons: Array = []
var pass_button: Button
var hint_button: Button
var play_button: Button
var start_button: Button
var top_table_selector: OptionButton
var retry_button: Button
var auto_button: Button
var clock: Label
var clock_plate: Control
var status: Label
var countdown_shake: Tween
var countdown_shake_target: Control
var balance: Label
var multiplier: Label
var landlord_multiplier_tag: Label
var multiplier_button: Button
var multiplier_popup: Panel
var multiplier_popup_pinned := false
var multiplier_values: Array[Label] = []
var multiplier_sources: Array[Label] = []
var multiplier_pointer: Polygon2D
var multiplier_divider: ColorRect
var result_panel: Control
var pending_action_feedback: Dictionary = {}
var last_revision := -1
var hint_index := 0
var effects := preload("res://scripts/doudizhu_effects.gd").new()
var shown_phase := ""
var pulse := 0.0
var chat_menu: Panel
var landlord_badges: Array = []
var last_clock := -1
var local_clock: Label
var motion_sources: Dictionary = {}
var clearing_trick := false
var double_buttons: Array[Button] = []
var dragging := false
var drag_value := true
var drag_start := Vector2.ZERO
var drag_touch := -1
var drag_moved := false
var pull_run_down:=false
var drag_anchor := -1
var drag_last_endpoint := -1
var drag_baseline: Array = []
var drag_range_cards: Array = []
var drag_pending: Array = []
var counter_panel: Control
var counter_open := false
var opening_magnet: CheckButton
var result_magnet: CheckButton
var magnet_selected := false
var counter_preferred_open := true
var counter_button: Button
var counter_motion: Tween
var presentation_generation := 0
var presented_round := ""
var presented_phase := ""
var presented_landlord := -1
var heard_result_round := ""
var presentation_layer: Control
var previous_hand_ids: Array = []
var deal_display_active := false
var deal_visual_counts: Array[int] = [0,0]
var deal_player_cards: Array = []
var deal_pile_cards: Array[Card] = []
const LANDLORD_HAT = preload("res://assets/doudizhu/landlord_hat_v2.png")

const CLOCK_SHELL = preload("res://assets/doudizhu/clock_shell_v1.png")
const HAND_Y := 678.0
const ACTION_Y := 566.0
const Seats = preload("res://scripts/ddz_seats.gd")
var player_actor: TextureRect
const SEAT_ACTION_CENTERS := [Vector2(888,507),Vector2(646,319),Vector2(1124,319)]
const Gesture=preload("res://scripts/ddz_gesture.gd")
var performers:Array[Gesture]=[]
const HAND_RAISED_Y := 636.0
const NPC_BACK_POSITIONS := [Vector2(224,314),Vector2(1548,314)]
const DEAL_WAVE_GAP := 0.26
const DEAL_SEAT_GAP := 0.035
const DEAL_CARD_FLIGHT := 0.18

func _ready() -> void:

	stage = Control.new()
	stage.name = "DoudizhuComposition"
	stage.size = BASE
	add_child(stage)
	var bg := TextureRect.new()
	bg.texture = preload("res://assets/doudizhu/waterfront_table_v7.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var environment := preload("res://scripts/identity_room.gd").new()
	place(environment, "IdentityEnvironment", Rect2(0, 0, 1, 1))
	place(bg, "WaterfrontEnvironment", Rect2(0,0,1,1))
	var look: Dictionary=session.shop_inventory
	preload("res://scripts/ddz_salon.gd").apply_layers(session,environment,bg,look.felt.equipped,look.vista.equipped)
	opening_imprint = TextureRect.new()
	opening_imprint.texture = preload("res://assets/doudizhu/lakeside_felt_imprint_v2.svg")
	opening_imprint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	opening_imprint.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	opening_imprint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(opening_imprint, "LakesideFeltImprint", Rect2(0.333, 0.518, 0.334, 0.255))
	var imprint:=text_at("基础倍数 ×1    ·    底分 %d"%Config.BASE_STAKE,Rect2(606,525,460,28),19,Color(0.72,0.80,0.91,0.37))
	imprint.name="TableScoringImprint"
	imprint.add_theme_color_override("font_color",Color("f3dfb7cc"))
	imprint.add_theme_color_override("font_outline_color",Color("140e23ac"))
	imprint.add_theme_constant_override("outline_size",3)
	imprint.position.y = 518
	build_characters()
	build_hud()
	build_seats()
	public_layer = Control.new()
	public_layer.name = "PublicCards"
	public_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(public_layer)
	build_actions()
	hand_layer = Control.new()
	hand_layer.name = "PlayerHand"
	hand_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(hand_layer)
	build_footer()
	result_panel = preload("res://scripts/doudizhu_result.gd").new()
	result_panel.name = "RoundResult"
	stage.add_child(result_panel)
	result_panel.add_actions(leave, start_with_items)
	result_magnet = make_magnet_toggle(result_panel.sheet, Vector2(732, 535))
	presentation_layer=Control.new()
	presentation_layer.name="CardPresentation"
	presentation_layer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	presentation_layer.z_index=40
	stage.add_child(presentation_layer)
	effects.model = model
	effects.sound.connect(func(key: String, db: float):
		if get_parent().get("audio")!=null: get_parent().audio.play_doudizhu_effect(key,db))
	stage.add_child(effects)
	deal_pile_cards.clear()
	for i in 5:
		var offset:=Vector2(2,3)*float(4-i)
		var pile_card:=new_deal_card(0,true,DEAL_PILE_CENTER-DEAL_PILE_SIZE*0.5+offset,DEAL_PILE_SIZE,DEAL_PILE_SIZE.x)
		pile_card.modulate=Color.WHITE.darkened(float(4-i)*0.11)
		pile_card.name="DealPileCard"+str(i)
		pile_card.z_index=48+i
		pile_card.hide()
		deal_pile_cards.append(pile_card)
	model.active = true
	model.changed.connect(refresh)
	session.changed.connect(refresh_balance)
	model.action_applied.connect(animate_action)
	model.doubling_selected.connect(show_final_double)
	resized.connect(fit_safe_area)
	fit_safe_area()
	refresh()

func build_characters() -> void:
	var selected_id := int(session.selected_character)
	var near_seat := Seats.near_rect(selected_id)
	var seats := [near_seat,Rect2(290,177,226,305),Rect2(1274,177,226,305)]
	for i in 3:
		var socket := Control.new()
		socket.name="CharacterSocket"+str(i)
		socket.position=seats[i].position
		socket.size=seats[i].size
		socket.mouse_filter=Control.MOUSE_FILTER_IGNORE
		stage.add_child(socket)
		var actor := TextureRect.new()
		actor.name="SeatedPlayer"
		actor.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		actor.mouse_filter=Control.MOUSE_FILTER_IGNORE
		socket.add_child(actor)
		actor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if i==0:
			player_actor=actor
			actor.texture=Seats.player(selected_id)
			actor.set_meta("role",selected_id)
		else:
			socket.hide()
			stage.move_child(socket,stage.get_node("WaterfrontEnvironment").get_index())
			actor.flip_h=i==2
			npc_sockets.append(socket)
			npc_portraits.append(actor)
		var rig:=Gesture.new()
		rig.bind(actor,i)
		performers.append(rig)

func build_hud() -> void:
	add_edge_fade(true)
	var home: Button = preload("res://scripts/game_header.gd").home_button(self,leave,stage)
	home.tooltip_text = "返回首页，丢弃当前牌局"
	text_at("斗地主" if model.mode == 0 else model.Cut.NAMES[model.mode],Rect2(126,21,150,32),25,Color("f3e5c8"))
	var tier_badge:=text_at("● "+model.ai_difficulty,Rect2(126,59,90,24),16,Color("c8b7ee"))
	tier_badge.mouse_filter=Control.MOUSE_FILTER_PASS
	tier_badge.tooltip_text="本地牌局 · 发牌"+model.deal_difficulty+" / AI"+model.ai_difficulty
	local_clock = text_at("",Rect2(222,59,68,24),17,Color("d9dcec"))
	var counter_icon := icon_button("记牌器",Rect2(302,17,76,80),Rect2(648,0,88,92),toggle_counter,"CounterHelp")
	counter_button = counter_icon
	counter_icon.tooltip_text = "点击收起记牌器 · 显示未明牌数量"
	var icon: TextureRect = counter_icon.get_child(0)
	icon.texture = art_region(Rect2(648,0,88,92))
	var counter_frame := flat_panel(Rect2(408,18,626,72),Color("eeeae2"),10)
	counter_panel = counter_frame
	if model.mode==2: counter_panel.scale.x = .85
	counter_panel.name = "CardCounterExpanded"
	var frame: StyleBoxFlat = counter_frame.get_theme_stylebox("panel")
	frame.shadow_color = Color(0,0,0,0.18)
	frame.shadow_size = 0
	frame.set_border_width_all(0)
	var pointer := Polygon2D.new()
	pointer.name = "CounterPointer"
	pointer.position = Vector2(-8,32)
	pointer.polygon = PackedVector2Array([Vector2(8,0),Vector2(0,7),Vector2(8,14)])
	pointer.color = Color("eeeae2")
	counter_panel.add_child(pointer)
	var counter_separator:=ColorRect.new()
	counter_separator.position=Vector2(18,38)
	counter_separator.size=Vector2(588,2)
	counter_separator.color=Color(0.40,0.36,0.40,0.34)
	counter_separator.mouse_filter=Control.MOUSE_FILTER_IGNORE
	counter_panel.add_child(counter_separator)
	var labels := ["大王","小王","2","A","K","Q","J","10","9","8","7","6","5","4","3"]
	var counter_bold_font:=FontVariation.new()
	counter_bold_font.base_font=font
	counter_bold_font.variation_embolden=0.45
	for i in 15:
		var x := 12.0+i*40.0
		if i>0:
			var rule:=ColorRect.new()
			rule.position=Vector2(x,10)
			rule.size=Vector2(1,52)
			rule.color=Color(0.40,0.32,0.42,0.14)
			rule.mouse_filter=Control.MOUSE_FILTER_IGNORE
			counter_panel.add_child(rule)
		var label_color:=Color("201b2b") if i<2 else Color("554a53")
		var rank_label:=text_at(labels[i],Rect2(x,10,40,22),16 if i<2 else 18,label_color,counter_panel)
		if i>=2: rank_label.add_theme_font_override("font",counter_bold_font)
		var quantity := text_at("—",Rect2(x,44,40,19),15,Color("ac672f"),counter_panel)
		quantity.add_theme_font_size_override("font_size",15)
		counter_labels.append(quantity)
	var renew := hit_area("RenewCounter",Rect2(0,0,1,1),counter_requested.emit)
	renew.reparent(counter_panel,false)
	renew.tooltip_text = "点击续费记牌器"
	counter_panel.hide()
	counter_panel.modulate.a = 0.0
	preload("res://scripts/game_header.gd").task_button(self, Rect2(1330, 17, 80, 80), stage, true)
	auto_button = icon_button("托管",Rect2(1440,17,80,80),Rect2(488,0,72,64),toggle_auto,"AutoPlay")
	icon_button("更多",Rect2(1552,17,80,80),Rect2(568,0,72,64),func(): settings_requested.emit(),"MoreSettings")

func make_magnet_toggle(parent: Control, origin: Vector2) -> CheckButton:
	var toggle := CheckButton.new()
	Motion.bind_field(toggle)
	toggle.position = origin
	toggle.size = Vector2(245, 33)
	toggle.add_theme_font_override("font", font)
	toggle.add_theme_font_size_override("font_size", 18)
	for icon in ["checked", "unchecked", "checked_disabled", "unchecked_disabled"]:
		toggle.add_theme_icon_override(icon, Styles.switch_icon(icon.begins_with("checked"), icon.ends_with("disabled")))
	toggle.add_theme_stylebox_override("focus", Styles.button_skin("focus"))
	toggle.add_theme_color_override("font_disabled_color", Color("c8cede"))
	toggle.tooltip_text = "开局成功消耗 1 个，大小王发给你。无人叫地主重发时继续生效。"
	if model.mode==2: toggle.tooltip_text = "开局成功消耗 1 个，两副牌的四张王发给你。无人叫地主重发时继续生效。"
	parent.add_child(toggle)
	toggle.toggled.connect(set_magnet_selected)
	return toggle

func set_magnet_selected(enabled: bool) -> void:
	magnet_selected = enabled
	opening_magnet.set_pressed_no_signal(enabled)
	result_magnet.set_pressed_no_signal(enabled)

func start_with_items() -> void:
	if model.start_round("", magnet_selected):
		set_magnet_selected(false)

func toggle_counter() -> void:
	if not counter_available():
		counter_requested.emit()
		return
	counter_preferred_open = not counter_preferred_open
	update_counter()

func counter_available() -> bool:
	var tier: int = session.Tables.NAMES.find(model.deal_difficulty)
	return session.counter_expiry(tier) > int(Time.get_unix_time_from_system())

func update_counter() -> void:
	var has_cards := false
	if model.view.get("phase","") in ["bidding","playing"]:
		for card in hand_layer.get_children():
			if card.visible: has_cards=true; break
	var licensed := counter_available()
	var should_open := licensed and has_cards and counter_preferred_open
	counter_button.tooltip_text = ("点击收起记牌器" if counter_preferred_open else "点击展开记牌器")+" · 显示自己手牌以外的未出牌"
	if not licensed:
		counter_button.tooltip_text = "点击快捷购买记牌器"
	counter_button.modulate = Color("f0d5a3") if should_open else (Color.WHITE if licensed else Color("b6aa9f"))
	if should_open == counter_open: return
	counter_open=should_open
	if counter_motion != null and counter_motion.is_valid(): counter_motion.kill()
	counter_panel.show()
	counter_motion=create_tween().set_parallel(true)
	track_motion(counter_motion)
	counter_motion.tween_property(counter_panel,"modulate:a",1.0 if should_open else 0.0,0.22)
	counter_motion.tween_property(counter_panel,"position:x",408.0 if should_open else 394.0,0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not should_open: counter_motion.chain().tween_callback(counter_panel.hide)

func build_seats() -> void:
	for i in 3:
		var components:Array=[]
		var r := Rect2(15,846,105,40) if i==0 else Rect2(273 if i==1 else 1299,455,218,42)
		var nameplate:=flat_panel(r,Color("241929f5"),12)
		if i>0: components.append(nameplate)
		var plate: StyleBoxFlat=nameplate.get_theme_stylebox("panel")
		plate.border_color=Color("d6aa65")
		plate.set_border_width_all(2)
		var nickname: String = "我" if i == 0 else Config.NPC_NAMES[i-1]
		var nickname_label:=text_at(nickname,Rect2(r.position.x+14,r.position.y+6,r.size.x-28,34),22,Color("ffebc3"))
		nickname_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if i>0:
			components.append(nickname_label)
			npc_name_labels.append(nickname_label)
		var badge_rect := Rect2(190,779,71,99) if i==0 else Rect2(191 if i==1 else 1527,410,72,99)
		var badge := Control.new()
		badge.position = badge_rect.position
		badge.size = badge_rect.size
		badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
		stage.add_child(badge)
		if i>0: components.append(badge)
		var hat:=TextureRect.new()
		hat.name="LandlordHatIcon"
		hat.texture=LANDLORD_HAT
		hat.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		hat.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hat.position=Vector2(0,-1)
		hat.size=Vector2(badge_rect.size.x,79)
		hat.pivot_offset=hat.size*0.5
		hat.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var glow:=ShaderMaterial.new()
		glow.shader=preload("res://assets/doudizhu/landlord_glow.gdshader")
		hat.material=glow
		badge.add_child(hat)
		animate_landlord_hat(hat,glow)
		var caption:=text_at("地主",Rect2(0,76,badge_rect.size.x,21),17,Color("fff1d0"),badge)
		var seal:=flat_panel(Rect2(r.get_center().x-45,r.position.y-30,90,26),Color("713710"),2)
		seal.pivot_offset=seal.size*0.5
		seal.z_index=12
		var insert:=ColorRect.new()
		var metal:=ShaderMaterial.new()
		metal.shader=preload("res://assets/doudizhu/double_plaque.gdshader")
		insert.material=metal
		insert.mouse_filter=Control.MOUSE_FILTER_IGNORE
		insert.size=seal.size
		seal.add_child(insert)
		var inscribed:=text_at("",Rect2(Vector2.ZERO,seal.size),16,Color("fff3bf"),seal)
		inscribed.name="Factor"
		seal.hide()
		double_badges.append(seal)
		landlord_badges.append(badge)
		var declaration_size:=Vector2(260,60)
		var declaration_center:Vector2=SEAT_ACTION_CENTERS[i]
		var declaration:=text_at("",Rect2(declaration_center-declaration_size*0.5,declaration_size),34,Color("fff1da"))
		declaration.add_theme_color_override("font_shadow_color",Color(0.07,0.08,0.17,0.8))
		declaration.add_theme_constant_override("shadow_offset_y",2)
		declaration.add_theme_color_override("font_outline_color",Color("4a332e"))
		declaration.add_theme_constant_override("outline_size",6)
		role_labels.append(declaration)
		if i>0: components.append(declaration)
		if i > 0:
			var pos: Vector2=NPC_BACK_POSITIONS[i-1]
			var back:=TextureRect.new()
			var theme_id := Card.Themes.for_card(self, -1)
			back.texture = Card.Themes.BACKS[theme_id] if theme_id > 0 else Card.BACK_TEXTURE
			back.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			back.position=pos
			back.size=Vector2(44,65)
			back.mouse_filter=Control.MOUSE_FILTER_IGNORE
			stage.add_child(back)
			Card.Themes.sync_back_light(back, theme_id)
			seat_count_backs.append(back)
			var count := text_at("—",Rect2(pos,Vector2(44,65)),29,Color("fff7db"))
			count.z_index=60
			count.add_theme_color_override("font_outline_color",Color("151730"))
			count.add_theme_constant_override("outline_size",7)
			seat_counts.append(count)
			components.append_array([seat_count_backs.back(),count])
		if i>0: npc_nodes.append(components)

func animate_landlord_hat(hat: TextureRect, glow: ShaderMaterial) -> void:
	var light := hat.create_tween().set_loops()
	light.tween_method(func(value:float): glow.set_shader_parameter("glow_strength",value),0.10,0.72,0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	light.tween_method(func(value:float): glow.set_shader_parameter("glow_strength",value),0.72,0.10,0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var sway := hat.create_tween().set_loops()
	sway.tween_property(hat,"rotation",deg_to_rad(5),0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sway.tween_property(hat,"rotation",deg_to_rad(-5),1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sway.tween_property(hat,"rotation",0.0,0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func update_double_badge(seat: int, factor: int) -> void:
	var seal:=double_badges[seat]
	if factor<2:
		seal.hide()
		seal.set_meta("factor",0)
		return
	if int(seal.get_meta("factor",0))==factor: return
	seal.set_meta("factor",factor)
	var premium:=factor==4
	var center_x:=seal.position.x+seal.size.x*0.5
	seal.size.x=90.0 if premium else 58.0
	seal.position.x=center_x-seal.size.x*0.5
	seal.pivot_offset=seal.size*0.5
	var rim:=seal.get_theme_stylebox("panel") as StyleBoxFlat
	rim.shadow_color=Color("ffbd60",0.52) if premium else Color("341506",0.58)
	rim.shadow_size=4 if premium else 2
	var insert:=seal.get_child(0) as ColorRect
	insert.size=seal.size
	var metal:=insert.material as ShaderMaterial
	metal.set_shader_parameter("premium",premium)
	metal.set_shader_parameter("gleam",0.0)
	var mark:=seal.get_node("Factor") as Label
	mark.text="超级加倍" if premium else "加倍"
	mark.size=seal.size
	mark.add_theme_font_size_override("font_size",16)
	mark.add_theme_color_override("font_outline_color",Color("713710"))
	mark.add_theme_constant_override("outline_size",2)
	seal.show()
	seal.scale=Vector2.ONE*0.68
	seal.rotation=deg_to_rad(-12.0 if premium else -6.0)
	seal.modulate.a=0.0
	var reveal:=seal.create_tween().set_parallel(true)
	track_motion(reveal)
	reveal.tween_property(seal,"modulate:a",1.0,0.16)
	reveal.tween_property(seal,"scale",Vector2.ONE,0.43 if premium else 0.31).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	reveal.tween_property(seal,"rotation",0.0,0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.tween_property(metal,"shader_parameter/gleam",1.0,0.60 if premium else 0.42)

func build_actions() -> void:
	status = text_at("准备入座",Rect2(550,476,572,28),18,Color("e4eeff"))
	pass_button = game_button("不出",Rect2(538,ACTION_Y,185,86),pass_turn,"Pass",false,33)
	clock_plate=Control.new()
	clock_plate.name="TurnClock"
	clock_plate.position=Vector2(350,534)
	clock_plate.size=Vector2(101,101)
	clock_plate.scale = Vector2.ONE * .65
	clock_plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(clock_plate)
	var clock_icon:=TextureRect.new()
	clock_icon.texture=CLOCK_SHELL
	clock_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	clock_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clock_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clock_icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	clock_plate.add_child(clock_icon)
	clock=text_at("30",Rect2(18,37,65,32),28,Color("fff0c3"),clock_plate)
	clock.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	clock.add_theme_color_override("font_shadow_color",Color("25315a"))
	clock.add_theme_constant_override("shadow_offset_y",1)
	var seconds:=text_at("秒",Rect2(34,69,33,19),12,Color("fff0c3"),clock_plate)
	seconds.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint_button = game_button("提示" if model.mode==0 else "找炸弹",Rect2(753,ACTION_Y,185,86),hint,"Hint",false,33)
	play_button = game_button("出牌",Rect2(968,ACTION_Y,185,86),play_selected,"Play",true,34)
	for i in 2:
		var take: bool=i==1
		bid_buttons.append(game_button("叫地主" if take else "不叫",Rect2(601 if take else 851,ACTION_Y,220,86),func(): submit_bid_choice(take),"Bid"+str(i),take,32))
	opening_magnet = make_magnet_toggle(stage, Vector2(1338, 686))
	start_button = game_button("开始游戏",Rect2(686,509,300,112),start_with_items,"StartRound",true,42)
	top_table_selector = OptionButton.new()
	Motion.bind_field(top_table_selector)
	top_table_selector.position = Vector2(694, 443)
	top_table_selector.size = Vector2(284, 56)
	top_table_selector.add_theme_font_override("font", font)
	top_table_selector.add_theme_font_size_override("font_size", 23)
	for i in Config.TOP_STAKES.size():
		var base: int = Config.TOP_STAKES[i]
		top_table_selector.add_item("%s · 底分 %d" % [Config.TOP_NAMES[i], base])
	top_table_selector.item_selected.connect(func(index: int):
		model.top_stake = Config.TOP_STAKES[index]
		refresh())
	stage.add_child(top_table_selector)
	retry_button = game_button("重试结算",Rect2(696,514,290,68),func(): model.settle(); refresh(),"RetrySettlement",true)
	for i in 3:
		var factor: int=[1,2,4][i]
		double_buttons.append(game_button(["不加倍","加倍 ×2","超级加倍 ×4"][i],Rect2(446+i*270,ACTION_Y,240,86),func(): model.choose_double(factor),"DoubleChoice"+str(factor),i==2,30))

func build_footer() -> void:
	add_edge_fade(false)
	wallet_icon=art_at(Rect2(744,0,48,48),Rect2(58,890,34,34))
	text_at("我的现金",Rect2(81,882,122,19),14,Color("c7bdcf")).name="TableCurrency"
	balance = text_at("",Rect2(78,900,128,31),24,Color("f1d7a2"))
	balance.mouse_filter=Control.MOUSE_FILTER_PASS
	var plus := Motion.StableButton.new()
	plus.name="ChipInfo"
	plus.text="+"
	plus.position=Vector2(234,891)
	plus.size=Vector2(32,32)
	plus.add_theme_font_override("font",font)
	plus.add_theme_font_size_override("font_size",24)
	plus.add_theme_color_override("font_color",Color.WHITE)
	for state in ["normal","hover","pressed","focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color=Color("e8a454") if state!="pressed" else Color("cc853c")
		style.border_color=Color("ffedb1")
		style.set_border_width_all(1)
		style.set_corner_radius_all(21)
		plus.add_theme_stylebox_override(state,style)
	stage.add_child(plus)
	plus.text=""
	for state in ["normal","hover","pressed","focus"]: plus.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var plus_image:=TextureRect.new()
	plus_image.texture=skin_region(Rect2(1204,713,256,261))
	plus_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	plus_image.size=plus.size
	plus_image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	plus.add_child(plus_image)
	bind_feedback(plus)
	plus.pressed.connect(func(): currency_exchange_requested.emit("cash" if model.uses_cash() else "chips"))
	var exchange := hit_area("DoudizhuCurrencyExchange", Rect2(48.0 / BASE.x, 879.0 / BASE.y, 172.0 / BASE.x, 62.0 / BASE.y),
		func(): currency_exchange_requested.emit("cash" if model.uses_cash() else "chips"))
	exchange.tooltip_text = "快捷兑换"
	multiplier_button=Motion.StableButton.new()
	multiplier_button.name="MultiplierDetails"
	multiplier_button.accessibility_name = "查看倍数明细"
	multiplier_button.position=Vector2(1060,878); multiplier_button.size=Vector2(122,54)
	for state in ["normal","hover","pressed","focus"]: multiplier_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	multiplier_button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	stage.add_child(multiplier_button)
	var badge:=Panel.new()
	badge.position=Vector2(7,7); badge.size=Vector2(40,40); badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var badge_style:=StyleBoxFlat.new()
	badge_style.bg_color = Color("57381b")
	badge_style.border_color = Color("d8af65")
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(12)
	badge_style.shadow_color = Color(0, 0, 0, .45)
	badge_style.shadow_size = 3
	badge.add_theme_stylebox_override("panel",badge_style)
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text_at("倍",Rect2(0,0,40,40),23,Color("ffe3a4"),badge)
	multiplier_button.add_child(badge)
	Motion.bind_icon_feedback(multiplier_button, badge)
	multiplier=text_at("1",Rect2(52,4,64,46),32,Color("fff0c7"),multiplier_button)
	multiplier.add_theme_color_override("font_shadow_color",Color(0,0,0,0.86))
	multiplier.add_theme_constant_override("shadow_offset_y",2)
	multiplier_popup=flat_panel(Rect2(986,604,270,252),Color("1b2438"),11)
	multiplier_popup.name="MultiplierBreakdown"
	multiplier_popup.z_index=70
	var popup_style:StyleBoxFlat=multiplier_popup.get_theme_stylebox("panel")
	popup_style.border_color=Color("b79563")
	popup_style.set_border_width_all(1)
	popup_style.shadow_color=Color(0.03,0.05,0.10,0.42)
	popup_style.shadow_size=8
	var pointer:=Polygon2D.new()
	pointer.color=popup_style.border_color
	pointer.polygon=PackedVector2Array([Vector2(122,251),Vector2(148,251),Vector2(135,268)])
	multiplier_popup.add_child(pointer)
	multiplier_pointer=pointer
	var pointer_fill:=Polygon2D.new()
	pointer_fill.color=popup_style.bg_color
	pointer_fill.polygon=PackedVector2Array([Vector2(123,250),Vector2(147,250),Vector2(135,266)])
	pointer.add_child(pointer_fill)
	text_at("倍率组成",Rect2(14,10,242,26),20,Color("ffe5af"),multiplier_popup)
	var sources:=["初始倍率","抢地主","地主底牌","玩家加倍","炸弹与王炸","春天或反春天","原始倍率","倍率上限","结算倍率"]
	for i in sources.size():
		var y:=39.0+i*22.0+(5.0 if i==8 else 0.0)
		var source:=text_at(sources[i],Rect2(20,y,130,22),16,Color("ffe5af") if i==8 else Color("e3e9f3"),multiplier_popup)
		source.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		multiplier_sources.append(source)
		var value:=text_at("—",Rect2(145,y,105,22),16,Color("ffd698"),multiplier_popup)
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		multiplier_values.append(value)
	var divider:=ColorRect.new()
	divider.position=Vector2(20,216)
	divider.size=Vector2(230,1)
	divider.color=Color("5c554c")
	divider.mouse_filter=Control.MOUSE_FILTER_IGNORE
	multiplier_popup.add_child(divider)
	multiplier_divider=divider
	multiplier_popup.hide()
	multiplier_button.pressed.connect(toggle_multiplier_popup)
	multiplier_button.mouse_entered.connect(func():
		if not multiplier_popup.visible:
			multiplier_popup.show()
			Motion.arrive(multiplier_popup, Vector2(0, 6), .11))
	multiplier_button.mouse_exited.connect(func():
		if not multiplier_popup_pinned: multiplier_popup.hide())
	var chat := icon_button("",Rect2(1290,881,60,50),Rect2(488,104,72,64),open_chat,"Chat")
	chat.tooltip_text = "本地快捷短句"
	chat_menu = flat_panel(Rect2(1210,650,430,215),Color("1b3b70"),16)
	var phrases := ["大家好，祝你好运！", "这手牌有点意思。", "打得漂亮！", "别急，容我想一想。"]
	for i in phrases.size():
		var phrase: String = phrases[i]
		var option := game_button(phrase,Rect2(12,10+i*49,406,43),func(): notice_requested.emit("我："+phrase); chat_menu.hide(),"ChatPhrase"+str(i),false,20)
		option.reparent(chat_menu,false)
	chat_menu.hide()

func toggle_multiplier_popup() -> void:
	multiplier_popup_pinned=not multiplier_popup_pinned
	multiplier_popup.visible=multiplier_popup_pinned

func open_chat() -> void:
	chat_menu.visible = not chat_menu.visible
	if chat_menu.visible: Motion.arrive(chat_menu)

func refresh_balance() -> void:
	var cash: bool=model.uses_cash()
	var unit: String=" 元" if cash else " 筹码"
	var table_value: int=model.table_balance()
	var currency_texture: Texture2D=CASH_ICON if cash else preload("res://assets/ui/currency_chips_v2.png")
	wallet_icon.texture=currency_texture
	stage.get_node("TableCurrency").text="我的现金" if cash else "我的筹码"
	balance.text = ("¥" if cash else "")+money(table_value)
	balance.tooltip_text = str(table_value)+unit

func refresh() -> void:
	var v: Dictionary = model.view
	var snapshot: Dictionary=session.doudizhu_state.get("snapshot",{})
	var displayed_stake:=int(snapshot.get("base_stake", Config.regular_stake(model.deal_difficulty, model.wallet.cash_balance)))
	top_table_selector.visible = model.deal_difficulty == "顶富" and (not model.has_round() or model.can_leave())
	if top_table_selector.visible:
		top_table_selector.select(Config.TOP_STAKES.find(model.top_stake))
		displayed_stake = model.top_stake
		for i in Config.TOP_STAKES.size():
			top_table_selector.set_item_disabled(i, model.wallet.cash_balance < Config.top_minimum(Config.TOP_STAKES[i]))
		var top_progress: Dictionary = model.wallet.identity_profile
		var rung := int(top_progress.get("top_awarded", 0))
		top_table_selector.tooltip_text = "完成本档有效对局可积累下一桌席位资金" if rung < 4 else "五档顶富席位资金均已开放"
	stage.get_node("TableScoringImprint").text="基础倍数 ×1    ·    底分 %d"%displayed_stake
	refresh_balance()
	for i in 2:
		npc_name_labels[i].text = model.npc_name(i)
		var avatar_id: int=model.npc_avatar(i)
		if npc_portraits[i].get_meta("avatar",-1)!=avatar_id:
			npc_portraits[i].texture=Seats.opponent(avatar_id)
			npc_portraits[i].set_meta("avatar",avatar_id)
	auto_button.get_child(1).text = "取消" if model.automatic else "托管"
	auto_button.modulate = Color("ffdf8d") if model.automatic else Color.WHITE
	var phase := str(v.get("phase",""))
	var npc_live:=phase in ["bidding","playing","finished","redeal_pending"]
	for socket in npc_sockets: socket.visible=npc_live
	player_actor.visible=npc_live
	for components in npc_nodes:
		for item in components:
			if is_instance_valid(item): item.visible=npc_live
	var doubling: bool=model.in_doubling()
	var player_turn: bool = not model.busy and not model.save_failed and not model.presentation_paused and not doubling and int(v.get("current_seat",-1))==0
	var show_play_actions: bool = phase == "playing" and player_turn and not model.automatic
	pass_button.visible = show_play_actions
	hint_button.visible = show_play_actions
	play_button.visible = show_play_actions
	clock.visible = (phase == "bidding" and player_turn and not model.automatic) or show_play_actions
	clock_plate.visible = clock.visible
	clock_plate.position.x=803.0 if phase=="bidding" else 550.0
	clock_plate.position.y=BID_Y-7.0 if phase=="bidding" else ACTION_Y-9.0
	for button in double_buttons:
		button.visible=doubling and not model.presentation_paused
		button.disabled=model.busy or model.save_failed or not model.double_choice_pending(0) or model.automatic or model.presentation_paused
	pass_button.disabled = not player_turn or v.get("target",{}).is_empty() or model.automatic
	hint_button.disabled = not player_turn or model.automatic
	play_button.disabled = not player_turn or model.automatic or selected.is_empty()
	var robbing: bool=v.get("auction",{}).get("stage","")=="rob"
	for i in 2:
		bid_buttons[i].visible = phase == "bidding" and player_turn and not model.automatic
		bid_buttons[i].text=("抢地主" if i==1 else "不抢") if robbing else ("叫地主" if i==1 else "不叫")
		bid_buttons[i].disabled = not player_turn or model.automatic
	start_button.visible = not model.has_round() or model.can_leave()
	start_button.disabled = model.busy or model.presentation_paused
	start_button.text = "再来一局" if model.can_leave() and model.has_round() else "开始游戏"
	retry_button.visible = model.save_failed
	start_button.visible = start_button.visible and not model.save_failed
	if phase!="finished": closing_hand=false
	elif presented_phase=="playing" and not motion_sources.is_empty(): closing_hand=true
	if closing_hand: start_button.hide()
	result_panel.visible = phase == "finished" and not closing_hand and not model.busy and session.doudizhu_state.get("status","")=="settled"
	if result_panel.visible:
		result_panel.update_result(session.doudizhu_state)
		start_button.hide()
	status.text = "" if v.is_empty() else phase_caption(v)
	status.visible = not v.is_empty() and not model.presentation_paused and not model.busy and not (phase=="playing" and int(v.get("current_seat",-1))==0 and not doubling)
	if doubling:
		status.visible=not model.presentation_paused
		status.text="请选择加倍 · %s秒"%int(ceil(model.remaining))
	var magnets: int = session.magnet_stock()
	opening_magnet.visible = start_button.visible
	opening_imprint.visible = start_button.visible
	stage.get_node("TableScoringImprint").visible = not doubling and not start_button.visible
	for toggle in [opening_magnet, result_magnet]:
		toggle.text = "王炸磁铁 ×%s" % magnets if magnets > 0 else "王炸磁铁 · 无库存"
		toggle.disabled = magnets <= 0
	if result_panel.visible: status.hide()
	status.position.y=548.0 if doubling else (476.0 if phase!="playing" else 364.0)
	multiplier.text = str(model.effective_multiplier())
	multiplier.add_theme_font_size_override("font_size",32 if multiplier.text.length()<=3 else 16)
	var breakdown:Dictionary=session.doudizhu_state
	var event_factors: Dictionary=v.get("multiplier_breakdown",{})
	var cap:=int(snapshot.get("multiplier_cap",Config.TOP_ENGINE_LIMIT if model.deal_difficulty=="顶富" else Config.MULTIPLIER_CAP))
	var uncapped:=cap==Config.TOP_ENGINE_LIMIT and (snapshot.is_empty() or breakdown.has("scoring_v2"))
	var values: Array=[1,model.auction_product(breakdown),model.bottom_multiplier(v.get("bottom_cards",[]),breakdown),model.double_product(breakdown),
		model.event_multiplier(event_factors),model.spring_multiplier(event_factors),model.raw_multiplier(),cap,model.effective_multiplier()]
	var row_y:=39.0
	for index in values.size():
		var value_label:=multiplier_values[index]
		var source_label:=multiplier_sources[index]
		var show_row:=index==0 or index>=6 or int(values[index])>1
		value_label.visible=show_row
		source_label.visible=show_row
		if not show_row: continue
		if index==8:
			multiplier_divider.position.y=row_y+1.0
			row_y+=5.0
		value_label.text="无上限" if index==7 and uncapped else "×%d"%int(values[index])
		value_label.position.y=row_y
		source_label.position.y=row_y
		row_y+=22.0
	multiplier_popup.size.y=row_y+10.0
	multiplier_popup.position.y=856.0-multiplier_popup.size.y
	multiplier_pointer.position.y=multiplier_popup.size.y-252.0
	var choices:Array=breakdown.get("doubling",{}).get("choices",[0,0,0])
	for i in 3:
		landlord_badges[i].visible = int(v.get("landlord",-1))==i and not landlord_reveal_active
		role_labels[i].text=""
		role_labels[i].visible=false
	var auction: Dictionary=v.get("auction",{})
	if phase=="bidding" and not auction.is_empty() and not model.presentation_paused:
		var decisions:Array=auction.get("choices",[])
		var caller_index: int=-1
		for choice_index in decisions.size():
			if decisions[choice_index].take:
				caller_index=choice_index
				break
		if auction.get("stage","")=="call":
			var last_call:Array=[-1,-1,-1]
			for choice_index in decisions.size():
				var call_entry: Dictionary=decisions[choice_index]
				last_call[int(call_entry.seat)]=choice_index
			for seat in 3:
				if int(last_call[seat])>=0:
					var last_call_entry: Dictionary=decisions[int(last_call[seat])]
					role_labels[seat].text="叫地主" if last_call_entry.take else "不叫"
					role_labels[seat].visible=true
		else:
			var last_rob:Array=[-1,-1,-1]
			for choice_index in range(caller_index+1,decisions.size()):
				var rob_entry: Dictionary=decisions[choice_index]
				last_rob[int(rob_entry.seat)]=choice_index
			for seat in 3:
				if seat==int(auction.get("caller",-1)):
					role_labels[seat].text="轮到你抢地主" if seat==0 and int(v.get("current_seat",-1))==0 else ("等待回应" if auction.get("returned",false) else "叫地主")
					role_labels[seat].visible=true
				elif int(last_rob[seat])>=0:
					var last_rob_entry: Dictionary=decisions[int(last_rob[seat])]
					role_labels[seat].text="抢地主" if last_rob_entry.take else "不抢"
					role_labels[seat].visible=true
				elif seat==int(v.get("current_seat",-1)):
					role_labels[seat].text="等待抢地主"
					role_labels[seat].visible=true
		status.hide()
	for seat in 3:
		var factor:=int(choices[seat]) if seat<choices.size() else 0
		update_double_badge(seat,factor if phase in ["playing","finished"] else 0)
		if (doubling and not model.presentation_paused or seat==final_double_seat) and factor>0:
			role_labels[seat].text=["","不加倍","加倍 ×2","","超级加倍 ×4"][clampi(factor,0,4)]
			role_labels[seat].visible=true
	if not final_bid_feedback.is_empty():
		var final_seat:=int(final_bid_feedback.seat)
		role_labels[final_seat].text=auction_feedback(final_bid_feedback)
		role_labels[final_seat].show()
	for i in 2:
		seat_counts[i].visible=not v.is_empty() and phase in ["bidding","playing"]
		seat_count_backs[i].visible=seat_counts[i].visible
	if v.is_empty(): return
	var ranks: Array = v.get("counter",{}).get("ranks",[])
	for i in ranks.size():
		var index := 17-int(ranks[i].rank)
		if index in range(15):
			var remaining := int(ranks[i].outside_total)
			counter_labels[index].text = str(remaining)
			counter_labels[index].modulate.a = 0.46 if remaining==0 else 1.0
			counter_labels[index].add_theme_color_override("font_color",Color("dd5d52") if remaining==int(ranks[i].total) else (Color("aaa8a4") if remaining==0 else Color("9a7052")))
	shortest_hand=99
	if phase=="playing":
		for count in v.hand_sizes: shortest_hand=mini(shortest_hand,int(count))
	for i in 2:
		seat_counts[i].text = str(deal_visual_counts[i]) if deal_display_active else str(int(v.hand_sizes[i+1]))
		var left:=int(v.hand_sizes[i+1]) if phase=="playing" else 99
		seat_counts[i].pivot_offset=Vector2(22,32)
		seat_counts[i].scale=Vector2.ONE
		seat_counts[i].add_theme_color_override("font_color",Color("ff785c") if left==1 else (Color("ffce63") if left==2 else Color("fff7db")))
	var key := str(v.get("hand",[]))
	if key != hand_key:
		hand_key = key
		if str(v.round_id)!=presented_round: selected.clear()
		else: selected=selected.filter(func(id): return v.get("hand",[]).has(id))
		hint_index = 0
		build_hand(v.get("hand",[]))
		update_selection()
	if int(v.revision) != last_revision:
		last_revision = int(v.revision)
		draw_public(v)
	for c in hand_layer.get_children(): c.disabled = not can_select_hand()
	if model.busy and not pending_action_feedback.is_empty():
		var seat:=int(pending_action_feedback.seat)
		role_labels[seat].text=pending_action_feedback.text
		role_labels[seat].show()
	elif not model.busy:
		pending_action_feedback.clear()
	update_presentation(v)
	if is_instance_valid(landlord_multiplier_tag): landlord_multiplier_tag.visible=phase=="playing" and int(v.get("landlord",-1))>=0 and not model.presentation_paused

func can_select_hand() -> bool:
	return not model.paused and not model.presentation_paused and not model.automatic and model.view.get("phase","") in ["bidding","playing"]

func can_play_hand() -> bool:
	return can_select_hand() and not model.busy and not model.save_failed and not model.in_doubling() and model.view.get("phase","")=="playing" and int(model.view.get("current_seat",-1))==0

func phase_caption(v: Dictionary) -> String:
	match str(v.phase):
		"bidding":
			var action := "抢地主" if v.get("auction",{}).get("stage","")=="rob" else "叫地主"
			return "轮到你"+action if int(v.current_seat)==0 else model.npc_name(int(v.current_seat)-1)+"正在"+action
		"playing": return ("你的回合 · 请选择手牌" if int(v.current_seat)==0 else "%s出牌中" % model.npc_name(int(v.current_seat)-1)) + (" · 托管中" if model.automatic else "")
		"redeal_pending": return "三家不叫，重新发牌"
		"finished": return "本局已结束" if not model.save_failed else "保存失败，请重试结算"
	return ""

func submit_bid_choice(take: bool) -> void:
	if model.view.has("auction"):
		model.submit({"type":"rob_landlord" if model.view.auction.stage=="rob" else "call_landlord","take":take})
	else:
		model.submit({"type":"bid","score":mini(3,int(model.view.get("bid_current",0))+1) if take else 0})

func build_hand(hand: Array) -> void:
	finish_drag(false)
	var previous:Dictionary={}
	if not motion_sources.is_empty() and model.view.get("phase","")=="playing" and presented_phase=="playing" and not model.presentation_paused:
		for old in hand_layer.get_children(): previous[old.card_id]=old.position.x
	for child in hand_layer.get_children(): hand_layer.remove_child(child); child.queue_free()
	var sorted := display_hand_order(hand)
	var slots := hand_slots(sorted.size())
	for i in sorted.size():
		var c := Card.new()
		c.card_id = int(sorted[i])
		c.name = "HandCard"+str(c.card_id)
		c.size = HAND_CARD_SIZE
		c.exposed_width = c.size.x if i==sorted.size()-1 else slots[i+1].x-slots[i].x
		c.position = slots[i]
		c.pivot_offset=Vector2(c.size.x*0.5,c.size.y)
		c.rotation=0.0
		c.landlord = i==sorted.size()-1 and int(model.view.get("landlord",-1))==0
		hand_layer.add_child(c)
		c.gui_input.connect(func(event): hand_pointer(event,c))
		c.mouse_entered.connect(func():
			if can_select_hand() and not dragging and not c.raised and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				c.preview(self,7.))
		c.mouse_exited.connect(func():
			if not c.pending: c.preview(self,0.))
		if previous.has(c.card_id) and not is_equal_approx(previous[c.card_id],slots[i].x):
			c.position.x=previous[c.card_id]
			var close_gap:=c.create_tween()
			track_motion(close_gap)
			close_gap.tween_property(c,"position:x",slots[i].x,.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		c.mouse_filter=Control.MOUSE_FILTER_STOP

func hand_slots(count: int) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var gaps := maxi(0, count - 1)
	var step := minf(70.0, 1024.0 / maxi(1, gaps))
	var width := HAND_CARD_SIZE.x + step * gaps
	var start_x := 311.0 + maxf(0, (1148.0 - width) * .5)
	for i in count:
		positions.append(Vector2(start_x + i * step, HAND_Y))
	return positions

func display_hand_order(hand: Array) -> Array:
	var by_rank: Dictionary={}
	for card_id in Cards.sort_cards(hand):
		var rank:=Cards.rank_of(int(card_id))
		if not by_rank.has(rank): by_rank[rank]=[]
		by_rank[rank].append(int(card_id))
	var ranks:Array=by_rank.keys()
	ranks.sort()
	ranks.reverse()
	var ordered:Array=[]
	var previous_red:=false
	var has_previous:=false
	for rank in ranks:
		var remaining:Array=by_rank[rank].duplicate()
		remaining.reverse()
		var red_count:=0
		for card_id in remaining:
			var suit:=Cards.suit_of(int(card_id))
			if suit in [1,3] or int(card_id)%54==53: red_count+=1
		var black_count:=remaining.size()-red_count
		var group_previous_red:=previous_red
		var group_has_previous:=has_previous
		var first_red:=red_count>black_count or (red_count==black_count and (not previous_red if has_previous else Cards.suit_of(int(remaining[0])) in [1,3]))
		while not remaining.is_empty():
			var desired_red:=first_red if not group_has_previous else not group_previous_red
			var chosen_index:=-1
			for i in remaining.size():
				var candidate_id:=int(remaining[i])
				var candidate_suit:=Cards.suit_of(candidate_id)
				var candidate_red:=candidate_suit in [1,3] or candidate_id%54==53
				if candidate_red==desired_red:
					chosen_index=i
					break
			if chosen_index<0: chosen_index=0
			var chosen_id:=int(remaining[chosen_index])
			var chosen_suit:=Cards.suit_of(chosen_id)
			group_previous_red=chosen_suit in [1,3] or chosen_id%54==53
			group_has_previous=true
			ordered.append(chosen_id)
			remaining.remove_at(chosen_index)
		previous_red=group_previous_red
		has_previous=group_has_previous
	return ordered

func select_card(c: Button) -> void:
	if selected.has(c.card_id): selected.erase(c.card_id)
	else: selected.append(c.card_id)
	update_selection()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and dragging:
		finish_drag(false)

func hand_pointer(event: InputEvent, card: Button) -> void:
	if not (event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT)): return
	if not event.pressed or not can_select_hand() or dragging: return
	drag_touch = event.index if event is InputEventScreenTouch else -1
	drag_start = stage.get_global_transform_with_canvas().affine_inverse() * (card.get_global_transform_with_canvas() * event.position)
	drag_moved = false
	pull_run_down=false
	dragging = true
	drag_value=not selected.has(card.card_id)
	drag_anchor=card.get_index()
	drag_last_endpoint=-1
	drag_baseline=selected.duplicate()
	drag_range_cards.clear()
	drag_card(card)
	get_viewport().set_input_as_handled()

func drag_card(card: Button) -> void:
	var endpoint := card.get_index()
	if endpoint==drag_last_endpoint: return
	drag_last_endpoint=endpoint
	drag_pending=drag_baseline.duplicate()
	var range_cards: Array = []
	for i in range(mini(drag_anchor,endpoint),maxi(drag_anchor,endpoint)+1):
		var id: int = hand_layer.get_child(i).card_id
		range_cards.append(id)
		if drag_value and not drag_pending.has(id): drag_pending.append(id)
		elif not drag_value: drag_pending.erase(id)
	drag_range_cards=range_cards
	for c in hand_layer.get_children():
		var inside:bool=c.get_index()>=mini(drag_anchor,endpoint) and c.get_index()<=maxi(drag_anchor,endpoint)
		if c.pending==inside: continue
		c.pending=inside
		c.preview(self,(10. if not c.raised else -7.) if inside else 0.,minf(.036,.006*absi(c.get_index()-drag_anchor)))
		c.queue_redraw()

func best_drag_move(range_cards: Array) -> Dictionary:
	var anchor_id: int = hand_layer.get_child(drag_anchor).card_id
	var cards:=straight_from_range(range_cards,anchor_id)
	return {} if cards.is_empty() else Rules.normalize(cards,"straight",Cards.rank_of(int(cards.back())), {"double_deck":model.mode==2})

static func straight_from_range(range_cards: Array, anchor_id: int) -> Array:
	var by_rank: Dictionary={}
	for id in range_cards:
		var rank:=Cards.rank_of(int(id))
		if rank in range(3,15) and (not by_rank.has(rank) or int(id)==anchor_id): by_rank[rank]=id
	var best: Array=[]
	var run: Array=[]
	for rank in range(3,16):
		if by_rank.has(rank):
			run.append(by_rank[rank])
			continue
		if run.size()>=5 and (run.size()>best.size() or (run.size()==best.size() and run.has(anchor_id))):
			best=run
		run=[]
	return best

func finish_drag(commit: bool) -> void:
	if not dragging: return
	dragging=false
	drag_touch = -1
	if commit and pull_run_down:
		drag_pending.clear()
	elif model.mode==0 and commit and drag_range_cards.size()>=5:
		var matched_move := best_drag_move(drag_range_cards)
		if not matched_move.is_empty():
			# Dragging a run again from an unraised duplicate must undo the run,
			# not replace its endpoint with another suit or select it again.
			var ranks:Dictionary={}
			for id in matched_move.cards: ranks[Cards.rank_of(id)]=true
			var covered:Dictionary={}
			var repeated:=false
			for id in drag_baseline:
				var rank:=Cards.rank_of(id)
				if ranks.has(rank):
					if covered.has(rank): repeated=true
					covered[rank]=true
			if covered.size()==ranks.size() and not repeated:
				drag_pending=drag_baseline.filter(func(id): return not ranks.has(Cards.rank_of(id)))
			elif drag_value:
				drag_pending = drag_baseline.filter(func(id): return id not in drag_range_cards)
				drag_pending.append_array(matched_move.cards)
	drag_last_endpoint=-1
	if commit: selected=drag_pending.duplicate()
	for c in hand_layer.get_children():
		if c.pending: c.preview(self,0.)
		c.pending=false
		c.queue_redraw()
	if commit: update_selection()
	drag_pending.clear()
	drag_baseline.clear()
	drag_range_cards.clear()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and is_instance_valid(multiplier_popup) and multiplier_popup.visible:
		var pointer:Vector2=stage.get_global_transform_with_canvas().affine_inverse()*event.position
		if not Rect2(multiplier_popup.position,multiplier_popup.size).has_point(pointer) and not Rect2(multiplier_button.position,multiplier_button.size).has_point(pointer):
			multiplier_popup_pinned=false
			multiplier_popup.hide()
	if not dragging: return
	if drag_touch >= 0:
		if not (event is InputEventScreenTouch or event is InputEventScreenDrag) or event.index != drag_touch: return
		if event is InputEventScreenTouch:
			if not event.pressed:
				finish_drag(not event.canceled and can_select_hand())
				get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		finish_drag(not event.canceled and can_select_hand())
		get_viewport().set_input_as_handled()
		return
	elif not event is InputEventMouseMotion or (event.button_mask & MOUSE_BUTTON_MASK_LEFT)==0:
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if not can_select_hand(): finish_drag(false); return
		var point: Vector2=stage.get_global_transform_with_canvas().affine_inverse()*event.position
		if not drag_moved and point.distance_squared_to(drag_start) < 36.0:
			get_viewport().set_input_as_handled()
			return
		drag_moved = true
		var cards := hand_layer.get_children()
		var travel:=point-drag_start
		var down:=not drag_value and travel.y>38. and absf(travel.x)<32. and drag_baseline.size()>=5
		if down:
			down=straight_from_range(drag_baseline,-1).size()==drag_baseline.size()
		if down!=pull_run_down:
			pull_run_down=down
			drag_last_endpoint=-1
			if down:
				for c in cards:
					c.pending=c.raised
					c.preview(self,-16. if c.raised else 0.)
					c.queue_redraw()
		if down:
			get_viewport().set_input_as_handled()
			return
		for i in range(cards.size()-1,-1,-1):
			if point.x>=cards[i].position.x or i==0:
				drag_card(cards[i]); break
		get_viewport().set_input_as_handled()

func update_selection() -> void:
	if not selected.is_empty(): performers[0].cue("look")
	for c in hand_layer.get_children():
		var raised: bool = selected.has(c.card_id)
		if c.raised == raised: continue
		c.raised = raised
		if c.has_meta("lift_motion"):
			var previous: Tween = c.get_meta("lift_motion")
			if previous.is_valid(): previous.kill()
		var tween := c.create_tween()
		c.set_meta("lift_motion",tween)
		track_motion(tween)
		var target_y:=HAND_RAISED_Y if c.raised else HAND_Y
		c.preview(self,0.)
		tween.tween_property(c,"position:y",target_y+(-2. if c.raised else 1.6),.09).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(c,"position:y",target_y,.043).set_trans(Tween.TRANS_SINE)
		c.queue_redraw()
	play_button.disabled = selected.is_empty() or not can_play_hand()

func hint() -> void:
	var legal: Array = model.view.get("legal_actions",[])
	if model.mode!=0:
		var counts := {}
		for id in model.view.hand:
			var rank := Cards.rank_of(id)
			counts[rank]=int(counts.get(rank,0))+1
		var bombs := {}
		for move in legal:
			if move.get("pattern")=="rocket": bombs[999]=move.cards
			elif move.get("pattern")=="bomb" and counts[move.main_rank]==move.cards.size():
				bombs[move.cards.size()*20+move.main_rank]=move.cards
		if bombs.is_empty():
			notice_requested.emit("没有可出的完整炸弹")
			return
		var keys := bombs.keys()
		keys.sort()
		selected=bombs[keys[hint_index%keys.size()]].duplicate()
		hint_index+=1
		update_selection()
		return
	var plays: Array = legal.filter(func(m): return m.type=="play")
	if plays.is_empty():
		notice_requested.emit("没有能压过当前牌型的手牌，可以选择不出")
		return
	var move: Dictionary = model.suggested if hint_index==0 and model.suggested.get("type")=="play" else plays[(hint_index-1+plays.size())%plays.size()]
	hint_index += 1
	selected = move.cards.duplicate()
	update_selection()

func play_selected() -> void:
	if selected.is_empty() or not can_play_hand(): return
	var options := {"double_deck":model.mode==2}
	var interpretations := Rules.classify(selected,options)
	for interpretation in interpretations:
		var move := Rules.normalize(selected,interpretation.pattern,int(interpretation.main_rank),options)
		if model.view.target.is_empty() or Rules.beats(move,model.view.target,options):
			model.submit(move)
			return
	notice_requested.emit("所选牌不构成有效牌型，或压不过当前牌")

func pass_turn() -> void:
	model.submit({"type":"pass"})

func toggle_auto() -> void:
	model.automatic = not model.automatic
	refresh()

func leave() -> void:
	return_requested.emit()

func draw_public(v: Dictionary) -> void:
	landlord_multiplier_tag=null
	for child in public_layer.get_children():
		if clearing_trick and child.has_meta("public_seat"):
			Flight.gather(self,child,0.,.20)
		else:
			public_layer.remove_child(child)
			child.queue_free()
	clearing_trick=false
	var bottom: Array = v.get("bottom_cards",[])
	if v.get("phase","") == "finished" and not closing_hand: return
	var bottom_count := 9 if model.mode==2 else 3
	for i in bottom_count:
		var c := Card.new()
		c.face_down = int(v.get("landlord",-1))<0 or bottom.size()!=bottom_count
		c.single_card = true
		if not c.face_down: c.card_id=int(bottom[i])
		c.position=Vector2(1042+i*52,25) if bottom_count==3 else Vector2(955+i*31,25)
		c.size=Vector2(44,65) if c.face_down else HAND_CARD_SIZE
		if not c.face_down:
			c.scale=Vector2.ONE*(65.0/HAND_CARD_SIZE.y)
		c.exposed_width=c.size.x
		c.mouse_filter=Control.MOUSE_FILTER_IGNORE
		public_layer.add_child(c)
	if int(v.get("landlord",-1))>=0:
		landlord_multiplier_tag=text_at("%d倍"%landlord_cards_multiplier(bottom),Rect2(1260 if bottom_count==9 else 1202,39,64,28),17,Color("fff1d1"),public_layer)
		landlord_multiplier_tag.rotation=-0.10
		landlord_multiplier_tag.add_theme_color_override("font_outline_color",Color("e77e32"))
		landlord_multiplier_tag.add_theme_constant_override("outline_size",4)
	var recent := {}
	for h in visible_trick(v.history):
		recent[int(h.seat)] = h
	var history: Array=v.get("history",[])
	if history.size()>=2:
		var first_pass: Dictionary=history[history.size()-2]
		var second_pass: Dictionary=history[history.size()-1]
		if first_pass.get("move",{}).get("type","")=="pass" and second_pass.get("move",{}).get("type","")=="pass":
			recent[int(first_pass.seat)]=first_pass
			recent[int(second_pass.seat)]=second_pass
	for seat in recent:
		var entry: Dictionary = recent[seat]
		var anchor:Vector2=SEAT_ACTION_CENTERS[seat]
		if entry.move.type == "pass":
			role_labels[seat].text="不出"
			role_labels[seat].visible=true
			continue
		var played: Array = entry.move.cards
		if model.mode==2: played = display_hand_order(played)
		# One horizontal fan per play. Long rival plays use the upper lane;
		# two long plays share the centre width at different heights.
		var wide:=played.size()>14
		var display_scale:=(91.0 if played.size()>26 else 104.0)/HAND_CARD_SIZE.y
		var card_size:=HAND_CARD_SIZE*display_scale
		var span:=Vector2(532,1252)
		var base_y:=minf(anchor.y-card_size.y*.5,ACTION_Y-30.-card_size.y)
		if seat!=0:
			if wide:
				var left_move:Dictionary=recent.get(1,{}).get("move",{})
				if seat==1 or left_move.get("cards",[]).size()<=14: base_y=128.
			else:
				span=Vector2(532,879) if seat==1 else Vector2(897,1252)
		var gaps:=maxi(0,played.size()-1)
		var card_step:=minf(38.,(span.y-span.x-card_size.x)/maxi(1,gaps))
		var width:=card_size.x+gaps*card_step
		var start:=clampf(anchor.x-width*.5,span.x,span.y-width)
		for i in played.size():
			var c := Card.new()
			c.card_id=int(played[i])
			c.position=Vector2(start+i*card_step,base_y)
			c.size=HAND_CARD_SIZE
			c.exposed_width=HAND_CARD_SIZE.x if i==gaps else card_step/display_scale
			c.scale=Vector2.ONE*display_scale
			c.mouse_filter=Control.MOUSE_FILTER_IGNORE
			c.set_meta("public_seat",seat)
			public_layer.add_child(c)
			if motion_sources.has(int(entry.seq)):
				var destination := c.position
				var sources: Dictionary=motion_sources[int(entry.seq)]
				c.position=sources.get(int(c.card_id),sources.get("origin",destination))
				Flight.flight(self,c,destination,str(entry.move.get("pattern","single")),i,played.size())
	motion_sources.clear()

func landlord_cards_multiplier(cards: Array) -> int:
	return model.bottom_multiplier(cards,session.doudizhu_state)

static func visible_trick(history: Array) -> Array:
	var cutoff:=0
	for i in range(1,history.size()):
		if history[i].move.type=="pass" and history[i-1].move.type=="pass": cutoff=i+1
	return history.slice(cutoff)

func animate_action(events: Array) -> void:
	for event in events:
		if event.type=="landlord_bid":
			if event.payload.get("ends_auction",false):
				final_bid_feedback=event.payload.duplicate()
				var final_seat:=int(final_bid_feedback.seat)
				role_labels[final_seat].text=auction_feedback(final_bid_feedback)
				role_labels[final_seat].show()
			var command: String
			if event.payload.stage=="call":
				command="call" if event.payload.take else "no_bid"
			else:
				command="rob" if event.payload.take else "no_rob"
			if event.payload.stage=="rob" and event.payload.take and event.payload.get("final_response",false): command="rob_max"
			if not command.is_empty(): get_parent().audio.play_doudizhu_command(command,"男声" if int(event.payload.seat)==1 else "女声")
			show_action_feedback(int(event.payload.seat),auction_feedback(event.payload))
		if event.type in ["bid_placed","player_passed"]:
			var seat:=int(event.payload.seat)
			var command := "pass"
			if event.type=="bid_placed":
				var score:=int(event.payload.score)
				command="no_bid" if score==0 and int(model.view.get("bid_current",0))==0 else ("no_rob" if score==0 else ("call" if int(model.view.get("bid_current",0))==0 else ("rob_max" if score==3 else "rob")))
			else:
				command="pass"
			if get_parent().get("audio")!=null: get_parent().audio.play_doudizhu_command(command,"男声" if seat==1 else "女声")
			if event.type=="player_passed":
				performers[seat].cue("pass")
				show_action_feedback(seat,"不出")
		if event.type=="trick_closed":
			clearing_trick=true
			sound("collect")
		if event.type!="cards_played": continue
		var seat:=int(event.payload.seat)
		effects.play(event.payload.move,seat)
		var final_state: Dictionary=session.doudizhu_state.get("snapshot",{})
		for kind in ["spring","anti_spring"]:
			if final_state.get(kind,false): effects.play({"pattern":kind},seat,.85)
		if get_parent().get("audio")!=null:
			get_parent().audio.play_doudizhu(event.payload.move,"男声" if seat==1 else "女声")
			get_parent().audio.play_doudizhu_pattern(event.payload.move)
		var blast:bool=event.payload.move.pattern in ["bomb","rocket"]
		performers[seat].cue("bomb" if blast else "play")
		if blast:
			for other in performers:
				if other.seat!=seat: other.after("hit",effects.IGNITE if event.payload.move.pattern=="rocket" else effects.DETONATE)
		var left:int=int(model.view.hand_sizes[seat])-event.payload.move.cards.size()
		if left==1: performers[seat].after("last",.58)
		if left in [1,2] and not blast:
			for other in performers:
				if other.seat!=seat: other.after("look",.47)
		var sources: Dictionary={"origin": performers[seat].grip()}
		motion_sources[int(event.seq)]=sources

func show_action_feedback(seat: int, value: String) -> void:
	pending_action_feedback={"seat":seat,"text":value}
	role_labels[seat].text=value
	role_labels[seat].show()

func auction_feedback(choice: Dictionary) -> String:
	if choice.stage=="call": return "叫地主" if choice.take else "不叫"
	return "抢地主" if choice.take else "不抢"

func show_final_double(seat: int, _factor: int) -> void:
	if model.in_doubling() or model.view.get("phase")!="playing": return
	var already_showing:=final_double_seat>=0
	final_double_seat=seat
	if already_showing: return
	model.presentation_paused=true
	finish_presentation(0.8)

func _process(delta: float) -> void:
	model.paused = is_instance_valid(get_parent().modal)
	if not model.paused:
		for rig in performers: rig.tick(delta,int(model.view.get("current_seat",-1)))
		if shortest_hand in [1,2]:
			for i in 2:
				var left:=int(model.view.hand_sizes[i+1])
				if left in [1,2]:
					seat_counts[i].scale=Vector2.ONE*(1.+(.15 if left==1 else .085)*pow(.5+.5*sin(pulse*(5.3 if left==1 else 3.6)),2.))
	if get_parent().get("audio")!=null and not model.view.is_empty():
		var phase:=str(model.view.get("phase",""))
		var short_hand:=false
		for count in model.view.get("hand_sizes",[]):
			if int(count)<=5: short_hand=true
		get_parent().audio.set_doudizhu_tension(phase=="playing" and short_hand,shortest_hand)
		var round_id:=str(model.view.get("round_id",""))
		if phase=="finished" and not closing_hand and round_id!="" and round_id!=heard_result_round:
			heard_result_round=round_id
			var state:Dictionary=session.doudizhu_state
			var result:Dictionary=state.get("host_settlement",{})
			var landlord:=int(model.view.get("landlord",-1))
			var side:=str(result.get("winner_side",model.view.get("winner_side","")))
			var won:bool=(side=="landlord" and landlord==0) or (side=="farmers" and landlord>0)
			for rig in performers:
				var victory:bool=(rig.seat==landlord)==(side=="landlord")
				rig.after("win" if victory else "loss",.62)
			var snapshot:Dictionary=state.get("snapshot",{})
			var spring:=bool(snapshot.get("spring",false)) or bool(snapshot.get("anti_spring",false))
			get_parent().audio.play_doudizhu_result(won,model.ai_difficulty=="顶富",spring)
	if dragging:
		if not can_select_hand(): finish_drag(false)
	update_counter()
	motions.sync(model.paused)
	clock.text = str(int(ceil(model.remaining)))
	var urgent: bool=model.remaining<=5.0
	clock.add_theme_color_override("font_color",Color("ff5d43") if urgent else Color("fff0c3"))
	if model.view.get("phase")=="bidding" and not model.busy:
		status.text = phase_caption(model.view)
	pulse += delta
	if model.in_doubling():
		status.text="请选择加倍 · %s秒"%int(ceil(model.remaining))
		status.add_theme_color_override("font_color",Color("ff5d43") if urgent else Color("e4eeff"))
	else:
		status.add_theme_color_override("font_color",Color("e4eeff"))
	update_countdown_shake()
	if int(pulse) != last_clock:
		last_clock=int(pulse)
		var time := Time.get_time_dict_from_system()
		local_clock.text="%02d:%02d" % [time.hour,time.minute]

func update_countdown_shake() -> void:
	var target: Control=clock_plate
	var should_shake: bool=model.remaining<=3.0 and clock.visible and not model.paused and not model.presentation_paused
	if not should_shake:
		stop_countdown_shake()
		return
	if countdown_shake!=null and countdown_shake.is_valid() and countdown_shake_target==target: return
	stop_countdown_shake()
	countdown_shake_target=target
	countdown_shake=target.create_tween().set_loops()
	countdown_shake.tween_property(target,"rotation",deg_to_rad(2),0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	countdown_shake.tween_property(target,"rotation",deg_to_rad(-2),0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	countdown_shake.tween_property(target,"rotation",0.0,0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func stop_countdown_shake() -> void:
	if countdown_shake!=null and countdown_shake.is_valid(): countdown_shake.kill()
	countdown_shake=null
	if is_instance_valid(countdown_shake_target): countdown_shake_target.rotation=0.0
	countdown_shake_target=null

static func money(value: int) -> String:
	if absi(value)<10000: return str(value)
	return ("%.3f" % (float(value)/10000.0)).trim_suffix("0").trim_suffix("0").trim_suffix("0").trim_suffix(".")+"万"

func _exit_tree() -> void:
	model.active = false
	model.paused = false
	model.presentation_paused=false
	super._exit_tree()
	stop_countdown_shake()

func sound(kind: String) -> void:
	if is_instance_valid(get_parent()) and get_parent().get("audio")!=null: get_parent().audio.play(kind)

func update_presentation(v: Dictionary) -> void:
	if not is_instance_valid(presentation_layer) or v.is_empty(): return
	var phase: String=v.phase
	var new_round: bool=presented_round!=str(v.round_id)
	var redeal: bool=presented_phase=="redeal_pending" and phase=="bidding"
	var take_bottom: bool=presented_phase=="bidding" and phase=="playing"
	var collect: bool=phase in ["finished","redeal_pending"] and presented_phase!=phase and not new_round
	var old_ids:=previous_hand_ids.duplicate()
	presented_round=str(v.round_id)
	presented_phase=phase
	presented_landlord=int(v.landlord)
	previous_hand_ids=v.hand.duplicate()
	if (new_round or redeal) and phase=="bidding":
		effects.clear()
		present_deal(true,[],Vector2(810,355))
	elif take_bottom:
		var extra: Array=v.hand.filter(func(id): return not old_ids.has(id))
		present_landlord_reveal(int(v.landlord),extra)
	elif collect:
		if closing_hand:
			model.presentation_paused=true
			var settle_motion:=create_tween()
			track_motion(settle_motion)
			settle_motion.tween_interval(.78)
			settle_motion.tween_callback(present_collect)
		elif phase=="redeal_pending" and not final_bid_feedback.is_empty():
			model.presentation_paused=true
			var pause:=create_tween()
			track_motion(pause)
			pause.tween_interval(0.52)
			pause.tween_callback(func():
				final_bid_feedback.clear()
				for label in role_labels: label.hide()
				present_collect())
		else:
			present_collect()
	elif new_round and phase=="finished":
		for card in hand_layer.get_children(): card.hide()

func present_landlord_reveal(seat: int, extra: Array) -> void:
	model.presentation_paused=true
	landlord_reveal_active=true
	landlord_badges[seat].hide()
	if seat == 0 and not extra.is_empty():
		# Keep the original hand contiguous until the complete sorted hand lands.
		var previous_cards: Array = model.view.hand.filter(func(id): return not extra.has(id))
		build_hand(previous_cards)
		update_selection()
		for card in hand_layer.get_children():
			card.disabled = true
	var hat:=TextureRect.new()
	hat.name="LandlordRevealHat"
	hat.texture=LANDLORD_HAT
	hat.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	hat.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hat.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hat.size=Vector2(224,184)
	hat.pivot_offset=hat.size*0.5
	hat.position=Vector2(836,438)-hat.pivot_offset
	hat.modulate.a=0.0
	hat.z_index=55
	presentation_layer.add_child(hat)
	var motion:=hat.create_tween()
	track_motion(motion)
	motion.tween_interval(0.52)
	motion.tween_callback(func():
		final_bid_feedback.clear()
		refresh())
	motion.tween_property(hat,"modulate:a",1.0,0.14)
	for angle in [-0.15,0.14,-0.09,0.0]:
		motion.tween_property(hat,"rotation",angle,0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var badge: Control=landlord_badges[seat]
	var icon: TextureRect=badge.get_node("LandlordHatIcon")
	var destination: Vector2=badge.position+icon.get_rect().get_center()-hat.pivot_offset
	motion.tween_property(hat,"position",destination,0.40).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.parallel().tween_property(hat,"scale",Vector2.ONE*(icon.size.x/hat.size.x),0.40)
	motion.tween_callback(func():
		hat.queue_free()
		landlord_reveal_active=false
		landlord_badges[seat].show()
		present_deal(false,extra,Vector2(1132,38)))

func ghost(origin: Vector2,target: Vector2,delay: float,face_id: int = -1,reveal: Control = null,cue: String = "deal") -> void:
	var card:=Card.new()
	card.face_down=face_id<0
	if face_id>=0: card.card_id=face_id
	card.position=origin
	card.size=Vector2(50,73)
	card.exposed_width=50
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	presentation_layer.add_child(card)
	var motion:=card.create_tween()
	track_motion(motion)
	motion.tween_interval(delay)
	motion.tween_callback(func():
		if cue!="": sound(cue))
	motion.tween_property(card,"position",target,0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_callback(func():
		if is_instance_valid(reveal): reveal.show()
		if cue=="deal": sound("land")
		card.queue_free())

func finish_presentation(duration: float, publish_hand: bool = false) -> void:
	var token:=presentation_generation
	var done:=create_tween()
	track_motion(done)
	done.tween_interval(duration)
	done.tween_callback(func():
		if token!=presentation_generation: return
		deal_display_active=false
		final_double_seat=-1
		deal_player_cards.clear()
		if publish_hand:
			build_hand(model.view.get("hand", []))
			update_selection()
			update_counter()
		for pile_card in deal_pile_cards:
			pile_card.hide()
			pile_card.modulate.a=1.0
		model.remaining=Config.TURN_SECONDS
		closing_hand=false
		model.presentation_paused=false
		refresh())

func present_deal(all_hands: bool,extra: Array,origin: Vector2) -> void:
	if not all_hands: performers[int(model.view.landlord)].receive(.5,.25,0.)
	presentation_generation+=1
	model.presentation_paused=true
	dragging=false
	for b in bid_buttons+double_buttons+[pass_button,hint_button,play_button,start_button]: b.disabled=true
	for b in bid_buttons+double_buttons+[pass_button,hint_button,play_button,start_button]: b.hide()
	clock.hide()
	clock_plate.hide()
	status.hide()
	sound("shuffle" if all_hands else "flip")
	if all_hands:
		for pile_card in deal_pile_cards:
			pile_card.modulate.a=.72
			pile_card.show()
			var pile_in:=pile_card.create_tween()
			track_motion(pile_in)
			pile_in.tween_property(pile_card,"modulate:a",1.0,0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var hand_cards:=hand_layer.get_children()
		var deal_slots: Array[Vector2]=[]
		var deal_slot_order: Array[int]=[]
		var deal_card_order: Array[int]=[]
		for slot_index in hand_cards.size():
			deal_slots.append(hand_cards[slot_index].position)
			deal_card_order.append(slot_index)
		var center_slot:int=floori(float(hand_cards.size())*0.5)
		deal_slot_order.append(center_slot)
		for distance in range(1,hand_cards.size()):
			if center_slot-distance>=0: deal_slot_order.append(center_slot-distance)
			if center_slot+distance<hand_cards.size(): deal_slot_order.append(center_slot+distance)
		deal_card_order.shuffle()
		for hand_card in hand_cards: hand_card.hide()
		deal_display_active=true
		deal_visual_counts[0]=0
		deal_visual_counts[1]=0
		for seat_count in seat_counts: seat_count.text="0"
		deal_player_cards.clear()
		deal_player_cards.resize(hand_cards.size())
		var deal_order: Array[int]=[0,2,1]
		var gap:=.143 if model.mode==2 else DEAL_WAVE_GAP
		var deal_end: float=maxi(0,hand_cards.size()-1)*gap+2.0*DEAL_SEAT_GAP+DEAL_CARD_FLIGHT
		for rig in performers:
			rig.receive(deal_end,gap,deal_order.find(rig.seat)*DEAL_SEAT_GAP+DEAL_CARD_FLIGHT-.13)
		var pile_departure:=create_tween()
		track_motion(pile_departure)
		pile_departure.tween_interval(deal_end)
		var set_pile_alpha:=func(alpha:float) -> void:
			for pile_card in deal_pile_cards: pile_card.modulate.a=alpha
		pile_departure.tween_method(set_pile_alpha,1.0,0.0,0.12)
		pile_departure.tween_callback(func():
			for pile_card in deal_pile_cards:
				pile_card.hide()
				pile_card.modulate.a=1.0)
		for turn_index in hand_cards.size():
			for seat_order_index in deal_order.size():
				var seat := deal_order[seat_order_index]
				var delay := turn_index*gap+seat_order_index*DEAL_SEAT_GAP
				var land_sound := seat_order_index==deal_order.size()-1
				if seat==0:
					var deal_slot_index:=deal_slot_order[turn_index]
					var deal_card_index:=deal_card_order[turn_index]
					animate_player_deal_card(hand_cards[deal_card_index],deal_slots[deal_slot_index],deal_slot_index,deal_card_index,delay,deal_end,land_sound)
				else:
					animate_opponent_deal_card(seat,delay,land_sound)
		finish_presentation(deal_end+1.03, true)
	elif int(model.view.landlord) == 0:
		var sorted := display_hand_order(model.view.hand)
		var slots := hand_slots(sorted.size())
		var extra_index:=0
		for i in sorted.size():
			if not extra.has(sorted[i]): continue
			ghost(origin, slots[i] + (HAND_CARD_SIZE - Vector2(50,73)) * .5, extra_index * .035)
			extra_index+=1
		finish_presentation(0.58 if model.mode==2 else 0.36, true)
	else:
		for i in (9 if model.mode==2 else 3): ghost(origin,performers[int(model.view.landlord)].grip()-Vector2(25,36),i*(.035 if model.mode==2 else .08))
		finish_presentation(0.58)

func new_deal_card(card_id:int,face_down:bool,position:Vector2,card_size:Vector2,exposed_width:float) -> Card:
	var card:=Card.new()
	card.card_id=card_id
	card.face_down=face_down
	card.position=position
	card.size=card_size
	card.exposed_width=exposed_width
	card.rotation=0.0
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	presentation_layer.add_child(card)
	return card

func animate_player_deal_card(reveal:Control,deal_slot:Vector2,deal_slot_index:int,index:int,delay:float,deal_end:float,land_sound:bool) -> void:
	var card_size:Vector2=reveal.size
	var flight_start_size:=DEAL_PILE_SIZE
	var source:=DEAL_PILE_CENTER-flight_start_size*0.5
	var card:=new_deal_card(int(reveal.get("card_id")),true,source,flight_start_size,float(reveal.get("exposed_width")))
	# During the unsorted fan the overlap order follows the card's temporary
	# slot, so the card faces render like the normal hand instead of covering
	# one another in their sorted identity order.
	card.z_index=deal_slot_index
	deal_player_cards[index]=card
	var motion:=card.create_tween()
	track_motion(motion)
	card.hide()
	motion.tween_interval(delay)
	motion.tween_callback(card.show)
	var fly_card:=func(progress:float) -> void:
		card.size=flight_start_size.lerp(card_size,smoothstep(.22,1.,progress))
		Flight.arc(card,source,deal_slot,progress,.15*sin(float(index)*2.4+1.),32.)
		var flip:=smoothstep(.55,1.,progress)
		card.scale.x=maxf(.025,absf(1.-2.*flip))
		card.position.x+=card.size.x*.5*(1.-card.scale.x)
		if flip>=.5 and card.face_down:
			card.face_down=false
			card.queue_redraw()
	motion.tween_method(fly_card,0.0,1.0,DEAL_CARD_FLIGHT)
	motion.tween_callback(func():
		card.face_down=false
		card.queue_redraw())
	if land_sound: motion.tween_callback(func(): sound("land"))
	motion.tween_interval(deal_end-delay-DEAL_CARD_FLIGHT)
	motion.tween_interval(0.12)
	# Narrow the shuffled hand into a visible same-height stack before it becomes one back.
	var stack_step:=3.0
	var stack_left:=810.0-card_size.x*0.5-float(deal_player_cards.size()-1)*stack_step*0.5
	var stack_position:=Vector2(stack_left+deal_slot_index*stack_step,deal_slot.y)
	motion.tween_property(card,"position",stack_position,0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	var single_back_position:=Vector2(810.0-card_size.x*0.5,deal_slot.y)
	motion.tween_property(card,"position",single_back_position,0.08).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	motion.tween_interval(0.025)
	motion.tween_property(card,"scale:x",0.0,0.04)
	motion.tween_callback(func():
		card.face_down=true
		card.queue_redraw()
		if index!=0: card.hide())
	motion.tween_property(card,"scale:x",1.0,0.05)
	motion.tween_interval(0.14)
	# The concealed stack opens directly into the sorted hand positions. Do not
	# expand back to the shuffled deal slots; that creates an unnecessary second
	# sideways movement after the cards have already been gathered.
	motion.tween_callback(func(): card.show(); card.z_index=index)
	var spread:=minf(.066,absf(reveal.position.x-885.)*.00012)
	motion.tween_interval(spread)
	motion.tween_property(card,"position",reveal.position,.27-spread).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_interval(0.035)
	motion.tween_property(card,"scale:x",0.0,0.035)
	motion.tween_callback(func(): card.face_down=false; card.queue_redraw())
	motion.tween_property(card,"scale:x",1.0,0.05)
	motion.tween_callback(func():
		if is_instance_valid(reveal): reveal.show()
		if is_instance_valid(card): card.queue_free())

func animate_opponent_deal_card(seat:int,delay:float,land_sound:bool) -> void:
	var target:Vector2=performers[seat].grip()-Vector2(18,26)
	var card_size:=Vector2(36,53)
	var source:=DEAL_PILE_CENTER-card_size*0.5
	var card:=new_deal_card(0,true,source,card_size,36.0)
	var motion:=card.create_tween()
	track_motion(motion)
	card.hide()
	motion.tween_interval(delay)
	motion.tween_callback(card.show)
	motion.tween_method(func(t:float): Flight.arc(card,source,target,t,.22 if seat==1 else -.22,21.),0.,1.,DEAL_CARD_FLIGHT)
	motion.tween_callback(func():
		deal_visual_counts[seat-1]+=1
		seat_counts[seat-1].text=str(deal_visual_counts[seat-1])
		if land_sound: sound("land")
		card.queue_free())

func present_collect() -> void:
	presentation_generation+=1
	model.presentation_paused=true
	dragging=false
	sound("collect")
	var index:=0
	for source in hand_layer.get_children()+public_layer.get_children():
		if not source is Card or not source.visible: continue
		var card:=Card.new()
		card.card_id=source.card_id
		card.face_down=source.face_down
		card.compact=source.compact
		card.scale=source.scale
		card.position=source.position
		card.size=source.size
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		presentation_layer.add_child(card)
		source.hide()
		Flight.gather(self,card,minf(.3,index*.006),.34)
		index+=1
	for seat in [1,2]:
		for i in int(model.view.hand_sizes[seat]):
			ghost(performers[seat].grip()-Vector2(25,36),Vector2(820,410),i*0.015,-1,null,"")
	finish_presentation(1.0)
