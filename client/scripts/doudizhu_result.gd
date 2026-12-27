extends Control

const Card = preload("res://scripts/doudizhu_card.gd")
const Config = preload("res://scripts/doudizhu_config.gd")
const GOLD := Color("ffdc94")
const FONT = preload("res://assets/club_ui_font.tres")
const SIZES := Vector2(1672,941)
var shade: ColorRect
var sheet: Control
var replay: Control
var title: Label
var score: Label
var detail: Label
var rows: Array[Label] = []
var round_id := ""
var peek := false

func _ready() -> void:
	size = SIZES
	z_index = 85
	mouse_filter = MOUSE_FILTER_STOP
	shade = ColorRect.new()
	shade.color = Color(0.045,0.045,0.052,0.74)
	shade.size = SIZES
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	replay = Control.new()
	replay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(replay)
	replay.hide()
	sheet = Control.new()
	sheet.position = Vector2(334,185)
	sheet.size = Vector2(1004,570)
	add_child(sheet)
	image(preload("res://assets/doudizhu/result_frame_v1.svg"),Rect2(0,0,1004,570),sheet)
	image(preload("res://assets/doudizhu/result_emblem_v1.png"),Rect2(377,-104,250,180),sheet)
	title = label_at("",Rect2(62,72,880,72),55,GOLD,sheet)
	score = label_at("",Rect2(62,146,880,66),45,GOLD,sheet)
	detail = label_at("",Rect2(62,218,880,35),22,Color("e2bb8e"),sheet)
	for i in 3:
		var y := 270 + i*55
		panel_at(Rect2(116,y,772,48),Color("341913") if i!=0 else Color("68371d"),sheet)
		rows.append(label_at("",Rect2(128,y,748,48),25,Color("fff0c7"),sheet))
	var inspect := make_button("",Rect2(49,104,105,76),false,self)
	image(preload("res://assets/doudizhu/result_fingerprint_v1.svg"),Rect2(27,10,50,54),inspect)
	inspect.tooltip_text = "按住查看牌桌，松开返回结算"
	inspect.focus_mode = FOCUS_NONE
	inspect.button_down.connect(set_peek.bind(true))
	inspect.button_up.connect(set_peek.bind(false))
	label_at("按住看牌",Rect2(34,181,136,30),19,GOLD,self)
	hide()

func add_actions(home: Callable, again: Callable) -> void:
	make_button("回到大厅",Rect2(326,470,164,56),false,sheet).pressed.connect(home)
	make_button("再来一局",Rect2(514,470,164,56),true,sheet).pressed.connect(again)

const Roster = preload("res://scripts/doudizhu_npcs.gd")
var result_state: Dictionary = {}

func update_result(state: Dictionary) -> void:
	var snapshot: Dictionary = state.get("snapshot",{})
	var receipt: Dictionary = state.get("host_settlement",snapshot.get("settlement",{}))
	var id := str(receipt.get("settlement_id",""))
	if id=="" or id==round_id:
		return
	round_id=id
	result_state = state
	var landlord := int(receipt.get("landlord_seat",0))
	var winner_landlord: bool = receipt.get("winner_side","")=="landlord"
	var won := winner_landlord==(landlord==0)
	var paid: Array = receipt.seat_deltas
	var unit := " 元" if state.get("currency","chips")=="cash" else " 筹码"
	title.text = "胜 利" if won else "惜 败"
	score.text = "%+d%s" % [int(paid[0]),unit]
	score.add_theme_color_override("font_color",GOLD if won else Color("ebaaa0"))
	detail.text = "%s获胜    ·    结算倍率 ×%d%s" % ["地主" if winner_landlord else "农民",int(receipt.multiplier),"    ·    按余额截赔" if receipt.get("scheduled_deltas",paid)!=paid else ""]
	for i in 3:
		var bankrupt: bool = i > 0 and Roster.seat_key(state, i - 1) in state.get("bankrupt_npcs", [])
		rows[i].text = "%s   ·   %s%s       %+d%s" % [seat_name(i),"地主" if i==landlord else "农民","  ·  破产" if bankrupt else "",int(paid[i]),unit]
	build_replay(snapshot,landlord)
	set_peek(false)
	sheet.modulate.a = 0.0
	create_tween().tween_property(sheet,"modulate:a",1.0,0.23)

func set_peek(enabled: bool) -> void:
	peek = enabled
	shade.visible = not enabled
	sheet.visible = not enabled
	replay.visible = enabled

func _process(_delta: float) -> void:
	if peek and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		set_peek(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and peek:
		set_peek(false)

func build_replay(snapshot: Dictionary, landlord: int) -> void:
	for child in replay.get_children():
		replay.remove_child(child)
		child.queue_free()
	panel_at(Rect2(226,169,1220,603),Color(0.045,0.06,0.085,0.93),replay)
	label_at("终局牌桌",Rect2(260,182,1152,53),33,GOLD,replay)
	var hands: Array = snapshot.get("hands",[[],[],[]])
	for i in 3:
		var y := 246 + 84*i
		label_at("%s · %s" % [seat_name(i),"地主" if landlord==i else "农民"],Rect2(260,y,200,63),23,GOLD,replay)
		var cards: Array = hands[i].duplicate()
		cards.sort()
		if cards.is_empty():
			label_at("已出完",Rect2(465,y,120,62),21,Color("d0c2a8"),replay)
		else:
			card_strip(cards,Vector2(471,y),64.0,898,replay)
	label_at("最后四手出牌",Rect2(260,499,1152,43),24,GOLD,replay)
	var plays: Array = snapshot.get("history",[]).filter(func(entry): return not entry.get("move",{}).get("cards",[]).is_empty())
	plays = plays.slice(maxi(0,plays.size()-4))
	for i in plays.size():
		var entry: Dictionary = plays[i]
		var origin := Vector2(260+float(i%2)*576,550+floori(float(i)/2)*95)
		label_at(seat_name(int(entry.seat)),Rect2(origin,Vector2(112,63)),20,GOLD,replay)
		card_strip(entry.move.cards,origin+Vector2(118,0),60.0,425,replay)

func card_strip(cards: Array, origin: Vector2, height: float, max_width: float, parent: Control) -> void:
	var factor := height/184.0
	var width := 124.0*factor
	var step := minf(width,(max_width-width)/maxi(1,cards.size()-1))
	for i in cards.size():
		var card := Card.new()
		card.card_id=int(cards[i])
		card.face_down=false
		card.size=Vector2(124,184)
		card.scale=Vector2.ONE*factor
		card.exposed_width=step/factor if i<cards.size()-1 else 124.0
		card.position=origin+Vector2(step*i,0)
		card.mouse_filter=MOUSE_FILTER_IGNORE
		parent.add_child(card)
		card.mouse_filter=MOUSE_FILTER_IGNORE

func seat_name(seat: int) -> String:
	return "我" if seat == 0 else Roster.nickname(Roster.seat_key(result_state, seat - 1))

func label_at(value: String, bounds: Rect2, pixels: int, ink: Color, parent: Control) -> Label:
	var node := Label.new()
	node.text=value
	node.position=bounds.position
	node.size=bounds.size
	node.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	node.mouse_filter=MOUSE_FILTER_IGNORE
	node.add_theme_font_override("font",FONT)
	node.add_theme_font_size_override("font_size",pixels)
	node.add_theme_color_override("font_color",ink)
	parent.add_child(node)
	return node

func image(texture: Texture2D,bounds: Rect2,parent: Control) -> void:
	var node := Sprite2D.new()
	node.texture=texture
	node.position=bounds.get_center()
	var natural := texture.get_size()
	node.scale=Vector2.ONE*minf(bounds.size.x/natural.x,bounds.size.y/natural.y)
	parent.add_child(node)

func panel_at(bounds: Rect2,fill: Color,parent: Control) -> Panel:
	var node := Panel.new()
	node.position=bounds.position
	node.size=bounds.size
	node.mouse_filter=MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color=fill
	skin.border_color=Color("9d6640")
	skin.set_corner_radius_all(13)
	skin.set_border_width_all(1)
	node.add_theme_stylebox_override("panel",skin)
	parent.add_child(node)
	return node

func make_button(value: String,bounds: Rect2,primary: bool,parent: Control) -> Button:
	var node := preload("res://scripts/ui_motion.gd").control()
	node.text=value
	node.position=bounds.position
	node.size=bounds.size
	node.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	node.add_theme_font_override("font",FONT)
	node.add_theme_font_size_override("font_size",25)
	var tint:=Color.WHITE
	node.add_theme_color_override("font_outline_color", Color("c55b0e") if primary else Color("4059b6"))
	node.add_theme_constant_override("outline_size",4)
	for state in ["normal","hover","pressed","focus"]:
		var skin:=StyleBoxTexture.new()
		skin.texture=preload("res://assets/doudizhu/lake_amber.svg") if primary else preload("res://assets/doudizhu/lake_slate.svg")
		for side in [SIDE_LEFT,SIDE_RIGHT]:
			skin.set_texture_margin(side,29)
			skin.set_content_margin(side,4)
		skin.modulate_color=Color(1.12,1.12,1.12) if state=="hover" else (Color(0.85,0.85,0.85) if state=="pressed" else Color.WHITE)
		node.add_theme_stylebox_override(state,skin)
	for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		node.add_theme_color_override(key,tint)
	parent.add_child(node)
	return node
