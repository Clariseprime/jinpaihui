extends "res://scripts/salon_table.gd"

const WAGERS := preload("res://assets/dice/salon_wagers.png")
var tray: TextureRect
var result_stake: Label
var result_return: Label
var result_side: Label
var model: Node
var cup: TextureRect
var cup_home := Vector2(696, 318)
var cup_shadow: TextureRect
var dice: Control
var phase_text: Label
var draft_label: Label
var result_label: Label
var result_detail: Label
var options: Array[Button] = []
var editable_buttons: Array[Button] = []
var confirm_button: Button
var next_button: Button
var draft_chips: Control
var npc_piles: Array[Control] = []
var npc_labels: Array[Label] = []
var cup_motion: Tween
var sequence := 0
var previous_phase := ""
var reveal_started := false
var pause_for_modal := false
var npc_motion: Tween

func dice_odds(base: int) -> String:
	var p:=preload("res://scripts/table_tiers.gd").percent("dice",model.table_tier)
	return str(base) if p==100 else "%.2f"%(float(base*p)/100.0)

func _ready() -> void:
	stage = Control.new()
	stage.name = "DiceTableComposition"
	stage.size = BASE
	add_child(stage)
	var environment := preload("res://scripts/identity_room.gd").new()
	environment.room_atlas = preload("res://assets/identity_dice_rooms.png")
	environment.configure(session)
	environment.modulate = Color(0.89, 0.86, 0.84)
	place(environment, "Room", Rect2(0, 0, 1, 1))
	var table := TextureRect.new()
	table.texture = preload("res://assets/bj_private_table.png")
	table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(table, "Table", Rect2(0, 0, 1, 1))
	preload("res://scripts/table_tiers.gd").watermark(self,"dice",model.table_tier,Rect2(0.37,0.550,0.26,0.038))
	build_people()
	Salon.seated_player(stage, session.selected_character)
	build_chrome()
	build_center()
	model.changed.connect(refresh)
	session.changed.connect(refresh)
	resized.connect(fit_safe_area)
	fit_safe_area()
	refresh()
	if model.phase == "shaking":
		shake_cup.call_deferred()
	elif model.phase in ["result", "settling"]:
		cup.visible = false
		dice.faces = model.result.faces.duplicate()
		dice.queue_redraw()

func area(x: float, y: float, width: float, height: float) -> Rect2:
	return Rect2(x/BASE.x,y/BASE.y,width/BASE.x,height/BASE.y)

func build_people() -> void:
	build_table_cast([Rect2(0.055,0.103,0.222,0.337),Rect2(0.378,0.083,0.308,0.326),Rect2(0.795,0.121,0.185,0.328)])
	for role in [["庄家", "cards", Rect2(0.334,0.185,0.085,0.047)], ["罗谦", "person", Rect2(0.254,0.250,0.083,0.047)], ["沈知夏", "person", Rect2(0.711,0.252,0.096,0.047)], ["玩家", "person", Rect2(0.023,0.876,0.103,0.076)]]:
		var marker := small_button("",role[2],func(): profile_requested.emit() if role[0]=="玩家" else notice_requested.emit(role[0]))
		marker.name = "DiceRole"+role[0]
		Salon.dress(marker, Salon.RUBY if role[0]=="玩家" else Salon.WALNUT)
		var caption: String = session.player_profile.get("nickname","玩家") if role[0]=="玩家" else role[0]
		button_content(marker,caption,load("res://assets/ui/"+role[1]+".svg"),22,23)
		var name_label := marker.find_children("*","Label",true,false)[0] as Label
		name_label.add_theme_font_override("font", Salon.SERIF)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.custom_minimum_size.x = 105 if role[0]=="玩家" else (76 if caption.length()>2 else 56)
		marker.set_meta("ui_rest_scale", Vector2.ONE)
		if role[0] != "玩家": marker.mouse_filter = Control.MOUSE_FILTER_IGNORE

func build_chrome() -> void:
	build_table_header("DiceLedger")
	var title := label("猜大小",area(742,10,188,58),37,Color("ffe2aa"))
	title.add_theme_font_override("font",Salon.SERIF)
	build_title_rules()
	build_wallet(Rect2(.142,.876,.248,.076), "DiceCurrencyExchange", "DiceCurrencyExchange")

func local_text(text: String, bounds: Rect2, font_size: int, parent: Control, ink: Color) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font",font)
	node.add_theme_font_size_override("font_size",font_size)
	node.add_theme_color_override("font_color",ink)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(node,"Text"+str(parent.get_child_count()),bounds,parent)
	return node

func build_center() -> void:
	tray = TextureRect.new()
	tray.texture = Salon.region(WAGERS,Rect2(776,546,752,440))
	tray.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(tray,"DiceLandingPad",area(634,391,404,198))
	cup_shadow = TextureRect.new()
	cup_shadow.texture = preload("res://assets/dice/cup_shadow.svg")
	cup_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(cup_shadow,"CupContactShadow",area(681,543,310,52))
	dice = preload("res://scripts/dice_faces.gd").new()
	place(dice,"RevealedDice",area(836,516,1,1))
	dice.scale = Vector2.ONE * .71
	cup = TextureRect.new()
	cup.texture = preload("res://assets/dice/cup_closed_v1.png")
	cup.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cup.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cup.position = cup_home
	cup.size = Vector2(280,266)
	cup.pivot_offset = Vector2(140,239)
	cup.name = "ClosedDiceCup"
	stage.add_child(cup)
	phase_text = label("摇盅中 · 可提前选注",area(631,414,410,34),22,GOLD)
	phase_text.position.y = 586
	phase_text.add_theme_font_override("font",Salon.SERIF)
	for i in 2:
		var pile := ChipView.new()
		place(pile,"DiceNPCChips"+str(i),area(462 if i==0 else 1160,510,120,55))
		pile.scale = Vector2.ONE*0.7
		pile.mouse_filter = Control.MOUSE_FILTER_STOP
		npc_piles.append(pile)
		npc_labels.append(label("等待落盅",area(346 if i==0 else 1046,553,308,42),21,CREAM))
	for i in 3:
		var button := Motion.StableButton.new()
		place(button,"DiceChoice"+str(i),area(447+i*272,625,234,88))
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.pressed.connect(func(): model.select(model.OPTIONS[i]))
		Motion.bind_button(button)
		button.set_meta("hover_scale",1.018)
		var texture := TextureRect.new()
		texture.texture = Salon.region(WAGERS,[Rect2(6,147,756,278),Rect2(775,147,754,278),Rect2(6,627,756,278)][i])
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		place(texture,"Plaque",Rect2(0,0,1,1),button)
		var glyph := local_text(["小","和","大"][i],Rect2(.105,.06,.32,.85),44,button,Color("fff0c9"))
		glyph.add_theme_font_override("font",Salon.SERIF)
		var odds := local_text(["4–13点\n净赢 %s 倍"%dice_odds(1),"14点\n净赢 %s 倍"%dice_odds(7),"15–24点\n净赢 %s 倍"%dice_odds(1)][i],Rect2(.39,.11,.455,.75),17,button,Color("fff0cd"))
		odds.add_theme_constant_override("line_spacing",0)
		var check := local_text("✓",Rect2(.80,-.12,.17,.38),26,button,Color("ffedac"))
		check.name = "Selected"
		check.add_theme_constant_override("outline_size",5)
		check.add_theme_color_override("font_outline_color",Color("543013"))
		options.append(button)
		for state in ["normal","hover","pressed","focus","disabled"]: button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	draft_chips = ChipView.new()
	draft_chips.denominations=preload("res://scripts/table_tiers.gd").denominations(model.table_tier)
	place(draft_chips,"DiceDraftChips",area(711,718,150,52))
	draft_chips.scale = Vector2.ONE*0.72
	draft_label = label("本局下注 0",area(852,718,265,38),26)
	draft_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var allin := small_button("ALL IN",area(1127,720,139,37),model.all_in)
	allin.name = "DiceAllIn"
	allin.add_theme_font_size_override("font_size",19)
	Salon.dress(allin,Salon.WALNUT)
	editable_buttons.append(allin)
	for i in 3:
		var denom: int = preload("res://scripts/table_tiers.gd").denominations(model.table_tier)[i]
		var button := hit_area("DiceChip"+str(denom),area(643+i*106,756,70,70),func():
			var old: int = model.draft_total()
			model.add_chip(denom)
			if model.draft_total()>old: Motion.sound(self,"chip_place"))
		button.set_meta("quiet_click",true)
		button.set_meta("chip_value", denom)
		var texture := TextureRect.new()
		texture.texture = preload("res://scripts/table_tiers.gd").chip_texture(denom,model.table_tier)
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		place(texture,"Denomination",Rect2(0,0,1,1),button)
		var digits := str(denom)
		var pixels := preload("res://scripts/table_tiers.gd").chip_number_size(digits, font, 22, 34.0)
		local_text(digits, Rect2(0,0,1,0.89), pixels, button, Color("fff0d1"))
		editable_buttons.append(button)
	for entry in [["取消",333,func(): model.clear(); model.select("")], ["撤销",430,model.undo], ["清空",527,model.clear]]:
		var button := small_button(entry[0],area(entry[1],758,88,49),entry[2])
		button.name = "Dice"+entry[0]
		button.set_meta("hover_scale",1.008)
		Salon.dress(button,Salon.JADE)
		button.add_theme_font_size_override("font_size",21)
		button.add_theme_color_override("font_color", Color("eed7ae"))
		button.add_theme_color_override("font_disabled_color", Color("a28e73"))
		editable_buttons.append(button)
	confirm_button = small_button("确认下注",area(1012,762,282,62),model.confirm)
	confirm_button.name = "DiceConfirm"
	style_primary(confirm_button)
	next_button = small_button("再来一局",area(693,838,286,62),start_next)
	next_button.name = "DiceNext"
	style_primary(next_button)
	result_label = label("",area(626,637,420,80),54)
	result_detail = label("",area(626,713,420,50),30,GOLD)
	result_side = label("",area(432,647,295,44),22,GOLD)
	result_stake = label("",area(432,689,295,45),24)
	result_return = label("",area(945,646,295,89),23)
	for text in [result_label,result_detail,result_side,result_stake,result_return]:
		text.add_theme_font_override("font",Salon.SERIF)
	var rules := Panel.new()
	place(rules,"DiceRules",area(1160,841,435,59))
	rules.add_theme_stylebox_override("panel",Salon.plaque(Salon.WALNUT))
	rules.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	local_text("四骰同点为豹子 · 大小通杀",Rect2(.08,0,.84,1),21,rules,Color("ffedc7"))

func style_primary(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 29)
	button.add_theme_color_override("font_color", Color("ffebc4"))
	button.add_theme_color_override("font_disabled_color", Color("c7b7a4"))
	Salon.dress(button,Salon.RUBY)

func refresh() -> void:
	var live: bool = model.phase in ["shaking","betting"]
	var editing: bool = model.editable()
	refresh_wallet(int(model.seat_net))
	for i in 3:
		options[i].visible = live
		options[i].disabled = not editing
		var selected: bool = model.choice==model.OPTIONS[i]
		var plaque: TextureRect = options[i].get_node("Plaque")
		var tint := Color(1.27,1.22,1.12) if selected else (Color.WHITE if model.choice=="" else Color(.75,.75,.75))
		if plaque.get_meta("target_tint",Color.TRANSPARENT) != tint:
			plaque.set_meta("target_tint", tint)
			var choice := Motion.tween(plaque, "choice").set_parallel()
			choice.tween_property(plaque, "modulate", tint, .1)
			# Move only the artwork. The wager target stays under the pointer.
			for piece in options[i].get_children():
				if piece is Control:
					if not piece.has_meta("rest_y"): piece.set_meta("rest_y",piece.position.y)
					choice.tween_property(piece,"position:y",float(piece.get_meta("rest_y")) - (4 if selected else 0),.12)
		options[i].get_node("Selected").visible = selected
	for button in editable_buttons:
		button.visible = live
		var denomination := int(button.get_meta("chip_value", 0))
		button.disabled = not editing
		if denomination > 0:
			var ceiling := mini(session.balance, preload("res://scripts/table_tiers.gd").maximum("dice", model.table_tier))
			button.disabled = not editing or model.draft_total() + denomination > ceiling
			button.modulate = Color(0.51, 0.51, 0.51) if button.disabled else Color.WHITE
		elif button.name == "DiceAllIn":
			button.disabled = not model.can_all_in()
			button.modulate = Color(0.51, 0.51, 0.51) if button.disabled else Color.WHITE
	confirm_button.visible = live
	confirm_button.disabled = not model.can_confirm()
	confirm_button.text = "已预下注 · 待落盅" if model.queued else ("提前下注" if model.phase=="shaking" else "确认下注")
	draft_label.visible = live
	draft_label.text = "本局下注 "+amount_text(model.draft_total())
	draft_chips.visible = live and model.draft_total()>0
	draft_chips.set_amount(model.draft_total())
	phase_text.text = "已预下注 · 落桌后自动确认" if model.queued else ("摇盅中 · 可提前选注" if model.phase=="shaking" else ("请下注" if model.phase=="betting" else "开盅中"))
	if editing and model.draft_total()>0 and model.draft_total()==session.balance:
		phase_text.text = "押上这把后，您将没有可用筹码"
	for i in 2:
		var npc: Dictionary = model.npcs[i]
		npc_piles[i].set_amount(int(npc.stake))
		npc_piles[i].visible = int(npc.stake)>0
		npc_labels[i].text = ("%s · 下注 %s" % [model.NAMES.get(npc.choice,""),npc.stake]) if int(npc.stake)>0 else "等待落盅"
		if model.phase=="result" and int(npc.stake)>0:
			var net: int = model.evaluate(model.result.faces,npc.choice,int(npc.stake)).net
			npc_labels[i].text += "   "+("+" if net>0 else "")+str(net)
	next_button.visible = model.phase in ["result","settling"]
	next_button.text = "重试结算" if model.phase=="settling" else "再来一局"
	result_label.visible = model.phase=="result"
	result_detail.visible = result_label.visible
	tray.visible = not live
	result_stake.visible = result_label.visible
	result_return.visible = result_label.visible
	result_side.visible = result_label.visible
	phase_text.add_theme_font_size_override("font_size",27 if result_label.visible else 21)
	if model.phase=="result":
		var evaluation: Dictionary = model.evaluate(model.result.faces,model.result.choice,int(model.result.stake))
		phase_text.text = "豹子 · 四骰同点" if evaluation.leopard else "%s 点 · %s" % [evaluation.sum,model.NAMES[evaluation.winning]]
		result_label.text = "本局获胜" if evaluation.won else "本局落败"
		if model.result.has("credit_limit"):
			result_label.text = "猜中 · 余额封顶"
		result_label.add_theme_color_override("font_color",Color("ffdf94") if evaluation.won else Color("f6e3bc"))
		var net := int(model.result.net)
		result_detail.text = ("净赢 +" if net>0 else "净输 ") + amount_text(absi(net)) + " 筹码" if net!=0 else "净盈亏 0 筹码"
		result_detail.add_theme_color_override("font_color",Color("e6ada3") if net<0 else GOLD)
		result_side.text = "本局下注 · " + str(model.NAMES[model.result.choice])
		result_stake.text = amount_text(int(model.result.stake)) + " 筹码"
		result_return.text = "实际返还\n%s 筹码" % amount_text(int(model.result.returned))
		Typography.fit_line(result_detail,30,16)
	if model.phase=="revealing" and not reveal_started:
		reveal_started = true
		reveal_cup()
	previous_phase = model.phase

func shake_cup() -> void:
	sequence += 1
	var token := sequence
	if cup_motion and cup_motion.is_valid(): cup_motion.kill()
	cup.visible = true
	cup.position = cup_home
	cup.rotation = 0
	cup.modulate.a = 1.0
	dice.faces = []
	dice.queue_redraw()
	Motion.sound(self,"dice_lift")
	cup_motion = create_tween()
	cup_motion.tween_property(cup,"position",cup_home+Vector2(0,-72),0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	cup_motion.parallel().tween_property(cup_shadow,"modulate:a",0.48,0.42)
	var shake_seconds:=randf_range(3.0,8.0)
	var swings:=ceili(shake_seconds/0.16)
	var swing_seconds:=shake_seconds/float(swings)
	for i in swings:
		var side := 1.0 if i%2==0 else -1.0
		if i%2==0: cup_motion.tween_callback(func(): Motion.sound(self,"dice_shake"))
		cup_motion.tween_property(cup,"position",cup_home+Vector2(side*22,-75+(i%3)*5),swing_seconds).set_trans(Tween.TRANS_SINE)
		cup_motion.parallel().tween_property(cup,"rotation",side*0.13,swing_seconds)
	cup_motion.tween_property(cup,"rotation",0.0,0.17)
	cup_motion.parallel().tween_property(cup,"position",cup_home+Vector2(0,-76),0.17)
	cup_motion.tween_property(cup,"position",cup_home+Vector2(0,3),0.23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	cup_motion.tween_callback(func(): Motion.sound(self,"dice_land"))
	cup_motion.parallel().tween_property(cup,"scale",Vector2(1.025,0.975),0.05)
	cup_motion.parallel().tween_property(cup_shadow,"modulate:a",1.0,0.09)
	cup_motion.tween_property(cup,"position",cup_home,0.12).set_trans(Tween.TRANS_SINE)
	cup_motion.parallel().tween_property(cup,"scale",Vector2.ONE,0.12)
	cup_motion.tween_callback(func():
		if token!=sequence: return
		model.landed()
		if model.phase=="betting": schedule_npcs(token))

func schedule_npcs(token: int) -> void:
	npc_motion = create_tween()
	npc_motion.tween_interval(0.35)
	npc_motion.tween_callback(func():
		if token==sequence: model.npc_bet(0))
	npc_motion.tween_interval(0.45)
	npc_motion.tween_callback(func():
		if token==sequence: model.npc_bet(1))

func _process(_delta: float) -> void:
	var app := get_parent()
	var blocked: bool = app != null and is_instance_valid(app.get("modal"))
	if blocked==pause_for_modal: return
	pause_for_modal = blocked
	for animation in [cup_motion,npc_motion]:
		if animation and animation.is_valid():
			if blocked: animation.pause()
			else: animation.play()

func reveal_cup() -> void:
	# Freeze the actual outcome only after atomic wager confirmation; hidden until lift.
	dice.faces = model.result.faces.duplicate()
	dice.queue_redraw()
	dice.modulate.a = 0
	tray.modulate.a = 0
	if cup_motion and cup_motion.is_valid(): cup_motion.kill()
	cup_motion = create_tween()
	cup_motion.tween_interval(0.38)
	cup_motion.tween_callback(func(): Motion.sound(self,"dice_lift"))
	cup_motion.tween_property(cup,"position",cup_home+Vector2(0,-112),0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	cup_motion.parallel().tween_property(dice,"modulate:a",1.0,0.22).set_delay(0.20)
	cup_motion.parallel().tween_property(tray,"modulate:a",1.0,0.20).set_delay(0.12)
	cup_motion.tween_property(cup,"position",cup_home+Vector2(235,-105),0.45).set_trans(Tween.TRANS_CUBIC)
	cup_motion.parallel().tween_property(cup,"modulate:a",0.0,0.35)
	cup_motion.tween_interval(0.35)
	cup_motion.tween_callback(func():
		if model.settle():
			Motion.sound(self,"win" if int(model.result.net)>0 else "lose")
			Motion.sound(self,"payout" if int(model.result.returned)>0 else "collect"))

func start_next() -> void:
	if model.phase=="settling":
		model.settle()
		return
	reveal_started = false
	if model.new_round(): shake_cup()

func _exit_tree() -> void:
	sequence += 1
	if cup_motion and cup_motion.is_valid(): cup_motion.kill()
	if npc_motion and npc_motion.is_valid(): npc_motion.kill()
