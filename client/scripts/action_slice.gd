extends "res://scripts/salon_table.gd"

signal double_confirmation_requested(quote: Dictionary)

const CardView = preload("res://scripts/card.gd")
const DemoState = preload("res://scripts/demo_state.gd")
const BlackjackFX = preload("res://scripts/blackjack_highlight.gd")
# Sampled from the approved v1-3 badge artwork; scoped to these four actions.
var ACTION_IVORY: Color = Styles.color("text")
var cards := {}
var points: Label
var turn: Label
var capture_path := ""
var action_buttons: Array[Button] = []
var action_icons: Array = []
var flow_layer: Control
var clock_label: Label
var wager_label: Label
var live_chips: Control
var points_frame: Panel
var dealer_score: Label
var npc_scores: Array[Label] = []
var npc_bet_labels: Array[Label] = []
var npc_net_labels: Array[Label] = []
var player_settlement_round := -1
var npc_settlement_rounds := {}
var legacy_info_nodes: Array = []
var center_inlays: Array = []
var seat_inlays: Node2D
const SHOE_EXIT := Vector2(1110, 466)
const CARD_SIZE := Vector2(0.0936 * BASE.y * CardView.POKER_RATIO / BASE.x, 0.0936)
var visual_ready := false
var previous_phase := ""
var previous_stake := 0
var incoming_chips: Array[Control] = []
var action_hold := 0.0
var npc_chips: Array[Control] = []
var result_focus: ColorRect
var auto_wait: Label
var focus_tween: Tween
var chatter: Node
var speech_bubble: PanelContainer
var dealer_speech_until := 0
var speech_tween: Tween
var blackjack_fx: Node2D

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if session == null and arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
	stage = Control.new()
	stage.name = "SafeComposition"
	stage.size = BASE
	add_child(stage)
	var room := preload("res://scripts/identity_room.gd").new()
	room.configure(session, preload("res://assets/bj_private_room.png"))
	room.modulate = Color(0.93, 0.91, 0.89)
	place(room, "Room", Rect2(0, 0, 1, 1))
	var table := TextureRect.new()
	table.texture = preload("res://assets/bj_private_table.png")
	table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(table, "Table", Rect2(0, 0, 1, 1))
	build_ambient_light()
	preload("res://scripts/table_tiers.gd").watermark(self,"blackjack",session.table_tier,Rect2(0.37,0.433,0.26,0.037))
	build_characters()
	var shoe := TextureRect.new()
	Salon.seated_player(stage, session.selected_character if session != null else 2)
	shoe.texture = Salon.card_shoe()
	shoe.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	shoe.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shoe.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(shoe, "CardShoe", Rect2(0.625, 0.372, 0.103, 0.185))
	shoe.z_index = 2
	blackjack_fx = BlackjackFX.new()
	blackjack_fx.view = self
	stage.add_child(blackjack_fx)
	blackjack_fx.payout_requested.connect(animate_blackjack_payout)
	blackjack_fx.finished.connect(func():
		refresh_result_focus()
		var next := flow_layer.find_child("NextRound", true, false)
		if next:
			next.disabled = false)
	build_table_marks()
	build_cards()
	build_chips()
	build_ui()
	compact_ui(stage, ["SeatedPlayer", "Room", "Table", "AmbientLight", "LeftNPC", "Dealer", "RightNPC", "CardShoe", "SeatProfit", "TableTitle", "NPCBetAmount0", "NPCBetAmount1"])
	build_result_focus()
	if session == null:
		apply_frame(DemoState.action_frame())
	else:
		session.changed.connect(refresh_game)
		session.clock_changed.connect(refresh_clock)
		refresh_game()
		chatter = preload("res://scripts/table_dialogue.gd").new()
		chatter.session = session
		chatter.npc_only = true
		chatter.spoken.connect(func(speaker: String, text: String):
			if Time.get_ticks_msec() >= dealer_speech_until:
				show_speech(speaker, text))
		chatter.dismissed.connect(func():
			if Time.get_ticks_msec() >= dealer_speech_until:
				hide_speech())
		add_child(chatter)
	resized.connect(fit_safe_area)
	fit_safe_area()
	if not capture_path.is_empty():
		capture_after_draw()

func build_ambient_light() -> void:
	var light := ColorRect.new()
	var glow := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
	void fragment(){
		vec2 q = (UV - vec2(0.50, 0.50)) * vec2(2.0, 2.0);
		float strength = (0.035 + 0.013 * sin(TIME * 0.72)) * exp(-dot(q, q) * 4.0);
		COLOR = vec4(1.0, 0.55, 0.22, strength);
	}"""
	glow.shader = shader
	light.material = glow
	place(light, "AmbientLight", Rect2(0.63, 0.12, 0.30, 0.28))

func show_dealer_voice(text: String, duration: float) -> void:
	dealer_speech_until = Time.get_ticks_msec() + roundi(duration * 1000)
	show_speech("荷官", text)
	speech_tween.tween_interval(maxf(0.0, duration - 0.18))
	speech_tween.tween_callback(hide_speech)

func hide_speech() -> void:
	if is_instance_valid(speech_bubble):
		if speech_tween and speech_tween.is_valid():
			speech_tween.kill()
		var old := speech_bubble
		speech_tween = old.create_tween()
		speech_tween.tween_property(old, "modulate:a", 0.0, 0.18)
		speech_tween.tween_callback(old.queue_free)

func show_speech(speaker: String, text: String) -> void:
	if speech_tween and speech_tween.is_valid():
		speech_tween.kill()
	if is_instance_valid(speech_bubble):
		speech_bubble.queue_free()
	speech_bubble = PanelContainer.new()
	speech_bubble.name = "CharacterSpeech"
	speech_bubble.z_index = 120
	speech_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(speech_bubble)
	var wrapped := balance_speech(text)
	var width := 150.0
	for line in wrapped.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 26)
	speech_bubble.position = {"荷官": Vector2(966, 111), "罗谦": Vector2(440, 298), "沈知夏": Vector2(1340 - width, 292)}[speaker]
	speech_bubble.custom_minimum_size = Vector2(width, 0)
	var style := Salon.plaque(Salon.PAPER)
	style.content_margin_left = 13
	style.content_margin_right = 13
	style.content_margin_top = 9
	style.content_margin_bottom = 10
	speech_bubble.add_theme_stylebox_override("panel", style)
	var words := Label.new()
	words.text = wrapped
	words.custom_minimum_size.x = width - 26
	words.add_theme_font_override("font", font)
	words.add_theme_font_size_override("font_size", 18)
	words.add_theme_color_override("font_color", Color("302a22"))
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech_bubble.add_child(words)
	var tail := Polygon2D.new()
	tail.color = Color("efe4cb")
	tail.polygon = PackedVector2Array([Vector2(-8, 20), Vector2(2, 14), Vector2(2, 29)]) if speaker in ["罗谦", "荷官"] else PackedVector2Array([Vector2(width + 8, 20), Vector2(width - 2, 14), Vector2(width - 2, 29)])
	speech_bubble.add_child(tail)
	speech_bubble.modulate.a = 0
	speech_tween = speech_bubble.create_tween()
	speech_tween.tween_property(speech_bubble, "modulate:a", 1.0, 0.18)

func balance_speech(text: String) -> String:
	var remaining := text
	var lines := PackedStringArray()
	while remaining.length() > 13:
		var target := int(ceilf(float(remaining.length()) / ceilf(float(remaining.length()) / 13.0)))
		var split := target
		var distance := 100
		for i in range(maxi(4, target - 3), mini(13, remaining.length() - 4)):
			if remaining[i - 1] in ["。", "，", "？", "！", "；"] and absi(i - target) < distance:
				split = i
				distance = absi(i - target)
		if remaining[split] in ["。", "，", "？", "！", "；"]:
			split += 1
		lines.append(remaining.left(split))
		remaining = remaining.substr(split)
	lines.append(remaining)
	return "\n".join(lines)

func build_characters() -> void:
	build_table_cast([Rect2(0.057, 0.098, 0.224, 0.342), Rect2(0.378, 0.082, 0.308, 0.326), Rect2(0.795, 0.104, 0.185, 0.328)])

func set_character_texture(seat: String, texture: Texture2D) -> void:
	assert(people.has(seat))
	people[seat].texture = texture

func build_table_marks() -> void:
	var marks := Node2D.new()
	marks.name = "FeltInlays"
	seat_inlays = marks
	stage.add_child(marks)
	for side in [-1, 1]:
		var curve := Line2D.new()
		curve.width = 1.8
		curve.default_color = Color("b99b4d")
		curve.antialiased = true
		for i in 41:
			var t := float(i) / 40.0
			var x := 0.100 + 0.148 * t
			var y := 0.487 + 0.067 * sin(t * PI) + 0.031 * t
			var point := Vector2(x, y) if side == -1 else Vector2(0.900 - 0.148 * t, y)
			curve.add_point(point * BASE)
		marks.add_child(curve)
	var first_center_inlay := stage.get_child_count()
	center_inlays = stage.get_children().slice(first_center_inlay)

func hand_area(seat: String, index: int, count: int) -> Rect2:
	if seat == "player":
		var step := minf(0.032, 0.14 / maxf(1, count - 1))
		return Rect2(Vector2(0.481 - (CARD_SIZE.x + step * (count - 1)) * 0.5 + step * index, 0.728), CARD_SIZE)
	if seat == "dealer":
		var step := minf(0.032, 0.13 / maxf(1, count - 1))
		return Rect2(Vector2(0.5 - (CARD_SIZE.x + step * (count - 1)) * 0.5 + step * index, 0.416), CARD_SIZE)
	var step := minf(0.028, 0.070 / maxf(1, count - 1))
	return Rect2(Vector2((0.173 if seat == "left" else 0.755) + step * index, 0.467), CARD_SIZE)

func build_cards() -> void:
	for seat in ["dealer", "left", "right", "player"]:
		cards[seat] = []
		# A fresh betting table has no cards. refresh_hand creates them on deal.
		if session != null and session.phase == "betting":
			continue
		for i in 2:
			var node := CardView.new()
			node.ui_font = font
			place(node, seat + "Card" + str(i), hand_area(seat, i, 2))
			cards[seat].append(node)

func build_chips() -> void:
	for seat in ["left", "right", "player"]:
		var chip := ChipView.new()
		if seat == "player":
			place(chip, "PlayerBetChips", Rect2(0.479, 0.642, 0.05, 0.04))
			chip.counts = [5]
			chip.tray = true
			chip.scale = Vector2.ONE
			live_chips = chip
		else:
			place(chip, seat + "BetChips", Rect2(0, 0, 0.06, 0.05))
			chip.set_anchors_preset(Control.PRESET_TOP_LEFT)
			chip.scale = Vector2(1.0, 1.0)
			chip.z_index = 6
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			chip.mouse_default_cursor_shape = Control.CURSOR_HELP
			npc_chips.append(chip)
			update_npc_chips(npc_chips.size() - 1, 100)

func update_npc_chips(index: int, amount: int) -> void:
	var chip: Control = npc_chips[index]
	chip.denominations=preload("res://scripts/table_tiers.gd").denominations(session.table_tier)
	chip.set_amount(amount)
	chip.visible = amount > 0
	var width: float = 50 + maxi(0, chip.colors.size() - 1) * 35
	var center: float = 22 + maxi(0, chip.colors.size() - 1) * 17.5
	chip.size = Vector2(width, 54)
	chip.position = Vector2(BASE.x * (0.275 if index == 0 else 0.875) - center * chip.scale.x, BASE.y * 0.605)

func build_result_focus() -> void:
	result_focus = ColorRect.new()
	place(result_focus, "ResultFocus", Rect2(0, 0, 1, 1))
	result_focus.z_index = 100
	result_focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform sampler2D screen_image : hint_screen_texture, repeat_disable, filter_linear; uniform float amount = 1.0; void fragment(){vec3 c=textureLod(screen_image,SCREEN_UV,0.0).rgb; float l=dot(c,vec3(0.2126,0.7152,0.0722)); vec3 quiet=mix(c,vec3(l),0.08)*0.94; COLOR=vec4(mix(c,quiet,amount),1.0);}"
	material.shader = shader
	result_focus.material = material
	result_focus.visible = false

func refresh_result_focus() -> void:
	var show_focus: bool = session.phase == "result" and not blackjack_fx.active
	for node in [turn, dealer_score] + npc_scores:
		node.z_index = 105 if show_focus else 0
	points_frame.z_index = 104 if show_focus else 0
	points.z_index = 105 if show_focus else 0
	if result_focus.visible == show_focus:
		return
	if focus_tween != null and focus_tween.is_valid():
		focus_tween.kill()
	result_focus.visible = show_focus
	if show_focus:
		var material: ShaderMaterial = result_focus.material
		material.set_shader_parameter("amount", 0.0 if visual_ready else 1.0)
		if visual_ready:
			focus_tween = create_tween()
			focus_tween.tween_method(func(value: float): material.set_shader_parameter("amount", value), 0.0, 1.0, 0.24)

func role_marker(text: String, icon_name: String, area: Rect2, local_player: bool = false, node_name: String = "") -> void:
	var marker := Control.new()
	place(marker, node_name if node_name != "" else ("PlayerIdentity" if local_player else "DealerIdentity"), area)
	var backing := Panel.new()
	var backing_style := Salon.plaque(Salon.RUBY if local_player else Salon.WALNUT)
	backing.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	backing.add_theme_stylebox_override("panel", backing_style)
	place(backing, "IdentityBacking", Rect2(-0.025, 0, 1.05, 1), marker)
	ui_icon(icon_name, "IdentityIcon", Rect2(0.092, 0.16, 0.20, 0.68), marker)
	var caption := Label.new()
	caption.text = text
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.add_theme_font_override("font", Salon.SERIF)
	caption.add_theme_font_size_override("font_size", 24)
	caption.add_theme_color_override("font_color", CREAM)
	place(caption, "IdentityName", Rect2(0.33, 0, 0.61, 1), marker)
	marker.pivot_offset = marker.size * 0.5
	marker.set_meta("ui_rest_scale", Vector2.ONE)
	if local_player:
		var open_profile := hit_area("OpenTablePlayerDetails", Rect2(0, 0, 1, 1), func(): profile_requested.emit())
		open_profile.reparent(marker, false)
		open_profile.tooltip_text = "查看玩家详情"

func build_ui() -> void:
	build_table_header("SeatProfit")
	var suit := TextureRect.new()
	suit.texture = preload("res://assets/ui/nav_spade.svg")
	suit.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	suit.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(suit, "TitleSpade", Rect2(0.462, 0.030, 0.014, 0.023))
	var title := label("21 点", Rect2(0.474, 0.010, 0.062, 0.062), 37, Color("ffe2aa"))
	title.name = "TableTitle"
	title.add_theme_font_override("font", Salon.SERIF)
	build_title_rules()
	role_marker("庄家", "cards", Rect2(0.335, 0.181, 0.085, 0.046))
	role_marker(str(session.player_profile.get("nickname", "玩家")), "person", Rect2(0.023, 0.870, 0.103, 0.078), true)
	role_marker("罗谦", "person", Rect2(0.235, 0.265, 0.079, 0.044), false, "LeftNPCIdentity")
	role_marker("沈知夏", "person", Rect2(0.724, 0.269, 0.088, 0.044), false, "RightNPCIdentity")
	build_wallet(Rect2(0.142, 0.871, 0.248, 0.078), "BlackjackCashExchange", "BlackjackChipExchange")
	auto_wait = label("", Rect2(0.29, 0.885, 0.42, 0.055), 28)
	auto_wait.name = "AutomaticWait"
	for i in 2:
		var x := 0.223 if i == 0 else 0.823
		var bet_text := label("", Rect2(x, 0.655, 0.104, 0.037), 19, GOLD)
		bet_text.name = "NPCBetAmount" + str(i)
		npc_bet_labels.append(bet_text)
		var net_text := label("", Rect2(0.151 if i == 0 else 0.733, 0.602, 0.12, 0.030), 19)
		net_text.name = "NPCNetResult" + str(i)
		npc_net_labels.append(net_text)
	var first_info_node := stage.get_child_count()
	dealer_score = label("", Rect2(0.425, 0.515, 0.15, 0.026), 18, Color("ddc691"))
	for i in 2:
		npc_scores.append(label("", Rect2(0.161 if i == 0 else 0.743, 0.568, 0.10, 0.028), 19, Color("ddc691")))
	points_frame = panel(Rect2(0.584, 0.744, 0.061, 0.052), 13, Color("f2d99c"))
	points_frame.add_theme_stylebox_override("panel", Salon.plaque(Salon.PAPER))
	points = label("", Rect2(0.584, 0.744, 0.061, 0.052), 28, Color("211b10"))
	turn = label("", Rect2(0.651, 0.744, 0.132, 0.050), 28)
	label("本局下注", Rect2(0.445, 0.583, 0.11, 0.029), 20, GOLD.darkened(0.1))
	legacy_info_nodes = stage.get_children().slice(first_info_node)
	var names := ["要牌", "停牌", "加倍", "超级加倍x2"]
	var centers := [0.467, 0.605, 0.743, 0.743]
	for i in 4:
		var action := Motion.StableButton.new()
		action.text = names[i]
		action.add_theme_font_override("font", font)
		action.add_theme_font_size_override("font_size", 26)
		action.add_theme_color_override("font_color", ACTION_IVORY)
		action.add_theme_color_override("font_hover_color", ACTION_IVORY)
		action.add_theme_color_override("font_pressed_color", ACTION_IVORY)
		action.add_theme_color_override("font_hover_pressed_color", ACTION_IVORY)
		action.add_theme_color_override("font_focus_color", ACTION_IVORY)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var skin := StyleBoxTexture.new()
			skin.texture = preload("res://assets/ui/bj_action_lacquer.png")
			skin.region_rect = Rect2(0, 102, 2172, 510)
			var tint := Color("cbe1ee") if i == 3 else Color.WHITE
			match state:
				"hover": tint *= Color(1.17, 1.12, 1.06, 1)
				"pressed": tint *= Color(0.76, 0.74, 0.70, 1)
				"disabled": tint = Color("82746a")
			skin.modulate_color = tint
			action.add_theme_stylebox_override(state, skin)
		var focus := StyleBoxFlat.new()
		focus.draw_center = false
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(8)
		focus.border_color = Color("ffe1a1")
		action.add_theme_stylebox_override("focus", focus)
		place(action, "Action" + str(i), Rect2(centers[i] - 0.072, 0.875, 0.144, 0.077))
		action.add_theme_constant_override("outline_size", 0)
		action.alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.mouse_filter = Control.MOUSE_FILTER_STOP
		action.focus_mode = Control.FOCUS_ALL
		action.add_theme_color_override("font_disabled_color", Styles.color("text").darkened(0.38))
		action_buttons.append(action)
		action.pressed.connect(on_action.bind(i))
		Motion.bind_button(action)
		action.tooltip_text = names[i]
		action_icons.append(build_action_icon(i, action))
	clock_label = label("", Rect2(0.722, 0.803, 0.15, 0.032), 18, Color("ddc691"))
	wager_label = label("", Rect2(0.566, 0.646, 0.10, 0.04), 21)

func _process(delta: float) -> void:
	if action_hold > 0:
		action_hold = maxf(0, action_hold - delta)
		if action_hold == 0:
			refresh_action_availability()

func refresh_action_availability() -> void:
	if session == null:
		return
	if session.phase == "acting" and session.can_act():
		turn.text = "补牌中…" if action_hold > 0 else "你的回合"
	for i in 4:
		action_buttons[i].disabled = (not session.can_act() if i < 2 else not session.can_double(i == 3)) or action_hold > 0
		if i >= 2:
			var percent: int = session.Tables.blackjack_percent(session.table_tier, i - 1)
			var terms := "%s：获胜净利润 ×%.2f" % ["超级加倍" if i == 3 else "加倍", percent / 100.0]
			if session.balance > 0 and not session.can_double(i == 3) and int(session.player.get("stake", 0)) + mini(session.balance, int(session.player.get("stake", 0))) > session.bet_limit():
				terms = "本桌下注上限：%s 筹码" % preload("res://scripts/amount_format.gd").number(session.bet_limit())
			action_buttons[i].tooltip_text = "本局已使用超级加倍" if i == 3 and int(session.player.get("double_count", 0)) >= 2 else ("目前仅有0筹码，无法追加下注" if session.balance <= 0 else terms)
		for icon in action_icons[i]:
			icon.modulate = Color(0.55, 0.55, 0.55, 1) if action_buttons[i].disabled else Color.WHITE

func on_action(index: int) -> void:
	if session == null:
		return
	if action_hold > 0:
		return
	match index:
		0: session.hit()
		1:
			Motion.sound(self, "stand")
			session.stand()
		2, 3:
			var result: Dictionary = session.request_double(index == 3)
			if result.status == "insufficient":
				double_confirmation_requested.emit(result)

func refresh_game() -> void:
	stage.get_node("AmbientLight").visible = int(session.graphics_options.get("msaa", 0)) > 0
	stage.get_node("CardShoe").visible = session.phase != "betting"
	update_turn_markers()
	var settled: bool = session.phase in ["revealing", "result"] and not session.player.is_empty() and session.player.get("result", "") != ""
	if session.phase == "betting" and previous_phase != "betting":
		for child in stage.get_children():
			if child.get_meta("settlement_pile", false):
				child.queue_free()
	refresh_wallet(session.seat_net())
	stage.get_node("PlayerIdentity/IdentityName").text = str(session.player_profile.get("nickname", "玩家"))
	for node in legacy_info_nodes:
		node.visible = true
	clock_label.visible = true
	wager_label.visible = true
	live_chips.anchor_left = 0.479
	live_chips.anchor_right = 0.529
	live_chips.tray = true
	refresh_hand("dealer", session.dealer.get("cards", []), not session.house_revealed())
	for i in 2:
		var npc: Dictionary = session.npcs[i]
		update_npc_chips(i, int(npc.get("stake", 0)))
		npc_chips[i].visible = int(npc.stake) > 0 and not (settled and npc.revealed)
		npc_bet_labels[i].text = "下注 %s" % amount_text(int(npc.stake)) if int(npc.stake) > 0 else ""
		npc_bet_labels[i].visible = npc_chips[i].visible
		Typography.fit_line(npc_bet_labels[i], 19, 14)
		var npc_done: bool = settled and npc.revealed
		var returned: int = int(npc.get("returned", session.outcome(npc.cards, session.dealer.cards, int(npc.stake)).returned)) + (int(npc.get("pool_bonus", 0)) if not npc.has("returned") else 0)
		var npc_net := returned - int(npc.stake)
		npc_net_labels[i].text = ("+" if npc_net > 0 else "") + amount_text(npc_net) + " 筹码" if npc_done else ""
		npc_net_labels[i].add_theme_color_override("font_color", Color("e0aaa3") if npc_net < 0 else (Color("bfd7ba") if npc_net > 0 else CREAM))
		npc_bet_labels[i].z_index = 105 if session.phase == "result" else 0
		npc_net_labels[i].z_index = 105 if session.phase == "result" else 0
		refresh_hand("left" if i == 0 else "right", npc.cards, not npc.revealed)
		npc_scores[i].text = "%s点 · %s" % [session.total(npc.cards).points, npc.result] if npc.revealed and npc.result != "" else ""
	dealer_score.text = "%s点%s" % [session.total(session.dealer.cards).points, " · 爆牌" if session.total(session.dealer.cards).points > 21 else ""] if session.house_revealed() else ""
	refresh_hand("player", session.player.get("cards", []), false)
	var has_player: bool = not session.player.is_empty()
	points.visible = has_player and not session.player.cards.is_empty()
	points_frame.visible = points.visible
	if points.visible:
		var score: int = session.total(session.player.cards).points
		points.text = str(score) + "点" if score <= 21 else "爆牌"
	var messages := {"dealing": "正在发牌", "acting": "你的回合", "dealer": "庄家行动", "npc-acting": "其他座位行动", "revealing": "正在结算", "result": "本局结束", "betting": "请选择下注"}
	turn.text = messages.get(session.phase, "等待开始")
	var reached_21: bool = has_player and session.player.cards.size() >= 2 and session.total(session.player.cards).points == 21
	auto_wait.visible = reached_21 and session.phase in ["npc-acting", "dealer"]
	auto_wait.text = "Blackjack · 等待其他座位" if reached_21 and session.player.cards.size() == 2 else "已达21点 · 等待其他座位"
	if auto_wait.visible:
		turn.text = "Blackjack" if session.player.cards.size() == 2 else "已达21点"
	if session.phase == "acting" and not session.can_act():
		turn.text = "等待结算" if has_player else "请选择下注"
	if has_player and session.player.get("result", "") != "":
		turn.text = {"赢": "本局获胜", "输": "本局落败", "和": "本局平局", "Blackjack": "Blackjack"}.get(session.player.result, session.player.result)
	var stake: int = int(session.player.get("stake", 0))
	if session.phase == "betting":
		live_chips.tray = false
		stake = session.draft_total()
	wager_label.text = str(stake) + " 筹码" if stake > 0 else ""
	live_chips.visible = stake > 0 and not settled
	live_chips.anchor_top = 0.642
	live_chips.anchor_bottom = 0.682
	if stake > 0:
		update_chip_preview(stake)
	refresh_action_availability()
	for i in 4:
		var double_stage: int = int(session.player.get("double_count", 0))
		action_buttons[i].visible = session.phase == "acting" and session.can_act() and (i < 2 or (i == 2 and double_stage == 0) or (i == 3 and double_stage >= 1))
	var phase_changed: bool = session.phase != previous_phase
	if phase_changed or (session.phase == "betting" and not refresh_draft_controls(stake)):
		rebuild_flow_controls()
		if visual_ready and phase_changed:
			Motion.enter(flow_layer)
			Motion.enter(turn)
	refresh_clock()
	apply_phase_layout()
	refresh_result_focus()
	if visual_ready:
		if phase_changed and session.phase == "betting":
			animate_npc_stakes()
		if phase_changed and session.phase == "acting":
			Motion.sound(self, "turn")
		if stake != previous_stake and session.phase == "betting" and previous_phase == "betting":
			animate_chip_transfer(stake > previous_stake, absi(stake - previous_stake))
		if stake > previous_stake and session.phase == "acting" and previous_phase == "acting":
			settlement_pile(stake - previous_stake, Vector2(345, 870), Vector2(824, 628), 0.0, "chip_place")
		if phase_changed and session.phase == "dealing":
			Motion.enter(live_chips)
			animate_shoe_ready()
		if settled and player_settlement_round != session.completed_rounds:
			player_settlement_round = session.completed_rounds
			animate_settlement()
		for i in 2:
			if settled and session.npcs[i].revealed and npc_settlement_rounds.get(i, -1) != session.completed_rounds:
				npc_settlement_rounds[i] = session.completed_rounds
				animate_npc_settlement(i)
	elif settled:
		player_settlement_round = session.completed_rounds
		for i in 2:
			if session.npcs[i].revealed:
				npc_settlement_rounds[i] = session.completed_rounds
	previous_phase = session.phase
	previous_stake = stake
	visual_ready = true

func update_turn_markers() -> void:
	var active := ""
	match session.phase:
		"acting":
			active = "PlayerIdentity"
		"dealer":
			active = "DealerIdentity"
		"npc-acting":
			for i in session.npcs.size():
				if not session.npcs[i].stood:
					active = "LeftNPCIdentity" if i == 0 else "RightNPCIdentity"
					break
	for id in ["PlayerIdentity", "DealerIdentity", "LeftNPCIdentity", "RightNPCIdentity"]:
		var marker: Panel = stage.get_node(id + "/IdentityBacking")
		marker.self_modulate = Color(1.42,1.29,1.04) if id == active else Color.WHITE

func animate_npc_stakes() -> void:
	if int(session.graphics_options.get("msaa", 0)) == 0:
		return
	for chip in npc_chips:
		if not chip.visible:
			continue
		var landing: Vector2 = chip.position
		chip.position -= Vector2(0, 44)
		chip.modulate.a = 0
		var slide := Motion.tween(chip, "npc_bet").set_parallel()
		slide.tween_property(chip, "position", landing, 0.29)
		slide.tween_property(chip, "modulate:a", 1.0, 0.22)

func refresh_hand(seat: String, values: Array, conceal: bool) -> void:
	var existing: Array = cards.get(seat, [])
	while existing.size() > values.size():
		var retired: Control = existing.pop_back()
		if visual_ready:
			retired.collect(SHOE_EXIT, existing.size() * 0.035)
		else:
			retired.queue_free()
	var count := values.size()
	var public_index: int = session.public_card_index(values)
	var display_indices: Array = range(count)
	if seat != "player" and public_index >= 0:
		display_indices.erase(public_index)
		display_indices.push_front(public_index)
	for i in count:
		var area := hand_area(seat, i, count)
		var source_index: int = display_indices[i]
		var value: Dictionary = {"face_down": true} if conceal and source_index != public_index else values[source_index]
		if i < existing.size():
			var node: Control = existing[i]
			node.rotation = 0.0
			var target: Vector2 = area.position * BASE
			if node.get_meta("area", Rect2()) != area:
				node.set_anchors_preset(Control.PRESET_TOP_LEFT)
				node.size = area.size * BASE
				Motion.tween(node, "flight").tween_property(node, "position", target, 0.24).set_trans(Tween.TRANS_QUART)
				node.set_meta("area", area)
			if node.get_meta("target_card", {}) != value:
				node.set_meta("target_card", value.duplicate())
				if visual_ready and node.face_down and not value.get("face_down", false):
					node.reveal(value)
				else:
					node.set_card(value)
		else:
			var node := CardView.new()
			node.ui_font = font
			place(node, seat + "Card" + str(i), area)
			node.set_anchors_preset(Control.PRESET_TOP_LEFT)
			node.position = area.position * BASE
			node.size = area.size * BASE
			node.rotation = 0.0
			node.set_card(value)
			node.set_meta("target_card", value.duplicate())
			node.set_meta("area", area)
			existing.append(node)
			if visual_ready:
				var delay: float = {"left": 0.0, "right": 0.10, "player": 0.20, "dealer": 0.30}[seat] if session.phase == "dealing" else 0.0
				node.fly_from(SHOE_EXIT, area.position * BASE, delay)
				action_hold = maxf(action_hold, 0.52 + delay)
	cards[seat] = existing

func animate_shoe_ready() -> void:
	Motion.sound(self, "shuffle")
	for i in 3:
		var back := CardView.new()
		back.ui_font = font
		stage.add_child(back)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.size = Vector2(64, 90)
		back.pivot_offset = back.size * 0.5
		back.position = SHOE_EXIT - back.size * 0.5 + Vector2((i - 1) * 18, -12)
		back.scale = Vector2.ONE * 0.55
		back.rotation = 0.0
		back.set_card({"face_down": true})
		var stack := Motion.tween(back)
		stack.tween_property(back, "position", SHOE_EXIT - back.size * 0.5, 0.32).set_delay(i * 0.035)
		stack.parallel().tween_property(back, "rotation", 0.0, 0.32)
		stack.parallel().tween_property(back, "scale", Vector2.ONE * 0.35, 0.32)
		stack.tween_property(back, "modulate:a", 0.0, 0.09)
		stack.tween_callback(back.queue_free)

func animate_chip_transfer(adding: bool, amount: int) -> void:
	Motion.sound(self, "chip_pick")
	var denoms := preload("res://scripts/table_tiers.gd").denominations(session.table_tier)
	var denomination: int = denoms[2] if amount >= denoms[2] else (denoms[1] if amount >= denoms[1] else denoms[0])
	var source := Vector2((0.433 + denoms.find(denomination) * 0.088) * BASE.x, 742)
	var destination := live_chips.position + Vector2(20, 10)
	if not adding:
		# The model has already accepted the undo. Reverse each affected flight
		# from its actual position instead of spawning a second copy at the tray.
		var reversed := false
		for i in range(incoming_chips.size()-1, -1, -1):
			var moving := incoming_chips[i]
			if int(moving.get_meta("draft_after")) <= session.draft_total(): continue
			incoming_chips.remove_at(i)
			fly_chip(moving, moving.get_meta("source"), false)
			reversed = true
		if reversed: return
	var chip := ChipView.new()
	chip.counts = [1]
	chip.colors = [ChipView.PALETTE[denomination]]
	stage.add_child(chip)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.position = source if adding else destination
	if adding:
		chip.set_meta("draft_after",session.draft_total())
		chip.set_meta("source",source)
		incoming_chips.append(chip)
	fly_chip(chip, destination if adding else source, adding)

func fly_chip(chip: Control, landing: Vector2, adding: bool) -> void:
	var flight := Motion.tween(chip)
	var origin := chip.position
	var height := minf(32.0, origin.distance_to(landing) * .13)
	var arc := func(t: float):
		chip.position = origin.lerp(landing, t) + Vector2.UP * (4.0 * height * t * (1.0-t))
	var duration := .29 if adding else .21
	flight.tween_method(arc, 0.0, 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	flight.parallel().tween_property(chip, "scale", Vector2.ONE * (.65 if adding else 1.0), duration)
	if adding: flight.tween_callback(incoming_chips.erase.bind(chip))
	flight.tween_callback(Motion.sound.bind(self, "chip_place"))
	flight.tween_property(chip, "modulate:a", 0.0, 0.08)
	flight.tween_callback(chip.queue_free)

func animate_settlement() -> void:
	var result: String = session.player.get("result", "")
	if session.total(session.player.cards).points == 21 and result in ["赢", "Blackjack", "和"]:
		hide_speech()
		blackjack_fx.begin(result == "和")
		return
	var won := result in ["赢", "Blackjack", "和"]
	var bonus := int(session.pending_result.get("pool_bonus", 0))
	Motion.sound(self, "draw" if result == "和" and bonus == 0 else ("win" if won else "lose"))
	var bank := Vector2(1005, 515)
	settlement_pile(int(session.player.stake), Vector2(824, 628), bank, 0.0, "collect")
	settlement_pile(int(session.pending_result.get("returned", 0)), bank, Vector2(345, 870), 0.45, "payout")
	print("SETTLEMENT_ANIMATION player round=", session.completed_rounds, " phase=", session.phase)

func animate_npc_settlement(index: int) -> void:
	var npc: Dictionary = session.npcs[index]
	if session.total(npc.cards).points == 21:
		blackjack_fx.npc_accent(index)
	var stake := int(npc.stake)
	var returned := int(npc.get("returned", session.outcome(npc.cards, session.dealer.cards, stake).returned)) + (int(npc.get("pool_bonus", 0)) if not npc.has("returned") else 0)
	var bank := Vector2(1005, 515)
	settlement_pile(stake, Vector2(BASE.x * (0.29 if index == 0 else 0.71), 510), bank, 0.0, "collect")
	var return_target := Vector2(BASE.x * (0.29 if index == 0 else 0.71),510) if blackjack_fx.active else Vector2(527 if index == 0 else 1279,292)
	settlement_pile(returned, bank, return_target, 0.45, "payout")
	print("SETTLEMENT_ANIMATION npc=", index, " round=", session.completed_rounds, " phase=", session.phase)

func animate_blackjack_payout() -> void:
	if session.player.get("result", "") not in ["赢", "Blackjack"]:
		return
	var amount := int(session.pending_result.get("returned", 0))
	if amount <= 0:
		return
	var chip := ChipView.new()
	chip.denominations=preload("res://scripts/table_tiers.gd").denominations(session.table_tier)
	chip.set_amount(amount)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.set_meta("settlement_pile", true)
	chip.z_index = 115
	chip.scale = Vector2.ONE * 0.75
	stage.add_child(chip)
	var offset := Vector2(22 + maxi(0, chip.colors.size()-1)*17.5, 20) * 0.75
	var origin := Vector2(1005,515) - offset
	var destination := live_chips.position + Vector2(110,35) - offset
	chip.position = origin
	var arc := Motion.tween(chip)
	arc.tween_method(func(t: float): chip.position = origin.lerp(destination,t) + Vector2(0,-sin(t*PI)*32),0.0,1.0,0.5)
	arc.tween_callback(Motion.sound.bind(self,"payout"))
	arc.tween_property(chip,"modulate:a",0.0,0.20)
	arc.tween_callback(chip.queue_free)
	print("BJ_PAYOUT_ANIMATION amount=",amount," model_returned=",session.pending_result.returned)

func settlement_pile(amount: int, origin: Vector2, destination: Vector2, delay: float, sound: String) -> void:
	if amount <= 0:
		return
	var chip := ChipView.new()
	chip.denominations=preload("res://scripts/table_tiers.gd").denominations(session.table_tier)
	chip.set_amount(amount)
	stage.add_child(chip)
	chip.set_meta("settlement_pile", true)
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.z_index = 115
	chip.scale = Vector2.ONE * 0.80
	var offset := Vector2(22 + maxi(0, chip.colors.size() - 1) * 17.5, 20) * 0.80
	chip.position = origin - offset
	chip.modulate.a = 0.0
	var flight := Motion.tween(chip)
	flight.tween_interval(delay)
	flight.tween_callback(Motion.sound.bind(self, sound))
	flight.tween_property(chip, "modulate:a", 1.0, 0.08)
	flight.tween_property(chip, "position", destination - offset, 0.52)
	flight.parallel().tween_property(chip, "scale", Vector2.ONE * 0.65, 0.52)
	flight.tween_property(chip, "modulate:a", 0.0, 0.14)
	flight.tween_callback(chip.queue_free)

func update_chip_preview(amount: int) -> void:
	live_chips.set_amount(amount)
	live_chips.scale = Vector2.ONE * (1.0 if live_chips.colors.size() == 1 else 0.82)

func refresh_clock() -> void:
	if session == null or clock_label == null:
		return
	if not session.player.is_empty() and session.player.get("result", "") != "" and not session.pending_result.is_empty():
		clock_label.text = "返还 %s 筹码" % int(session.pending_result.returned)
	else:
		clock_label.text = ""

func rebuild_flow_controls() -> void:
	if flow_layer != null:
		stage.remove_child(flow_layer)
		flow_layer.queue_free()
	flow_layer = Control.new()
	place(flow_layer, "PhaseControls", Rect2(0, 0, 1, 1))
	if session.phase == "betting":
		build_betting_layout()
	elif session.phase == "result":
		build_result_layout()

func is_result_layout() -> bool:
	return session != null and session.phase == "result"

func apply_phase_layout() -> void:
	var special: bool = session.phase == "betting" or is_result_layout()
	for node in center_inlays:
		node.visible = not special
	seat_inlays.visible = not is_result_layout()
	if not special:
		return
	for node in legacy_info_nodes:
		node.visible = false
	clock_label.visible = false
	wager_label.visible = false
	if session.phase == "betting":
		var max_count := 1
		for count in live_chips.counts:
			max_count = maxi(max_count, count)
		var pile_top := minf(14.0, 28.0 - (max_count - 1) * 6.0 - 11.0)
		var pile_scale := minf(1.22, 68.0 / (54.0 - pile_top))
		live_chips.scale = Vector2.ONE * pile_scale * UI_SCALE
		var pile_center := 22.0 + maxi(0, live_chips.colors.size() - 1) * 17.5
		live_chips.anchor_left = 0.437 - pile_center * pile_scale * UI_SCALE / BASE.x
		live_chips.anchor_right = live_chips.anchor_left + 0.05
		live_chips.anchor_top = (628.0 - 58.0 * pile_scale) / BASE.y
		live_chips.anchor_bottom = live_chips.anchor_top + 0.04
	else:
		live_chips.tray = true
		var pile_scale := 0.85 if live_chips.colors.size() == 1 else 0.72
		var pile_center := 23.0 + maxi(0, live_chips.colors.size() - 1) * 17.5
		live_chips.anchor_left = 0.31 - pile_center * pile_scale / BASE.x
		live_chips.anchor_right = live_chips.anchor_left + 0.05
		live_chips.anchor_top = 0.668
		live_chips.anchor_bottom = 0.708
		live_chips.scale = Vector2.ONE * pile_scale
	live_chips.move_to_front()
	live_chips.queue_redraw()

func flow_text(value: String, area: Rect2, font_size: int, color: Color = Color(-1, -1, -1)) -> Label:
	if color.r < 0:
		color = CREAM
	var node := Label.new()
	node.text = value
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	node.add_theme_constant_override("shadow_offset_y", 1)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(node, "PhaseText" + str(flow_layer.get_child_count()), area, flow_layer)
	return node

func result_text(value: String, area: Rect2, font_size: int) -> Label:
	var node := flow_text(value, area, font_size)
	node.z_index = 105
	node.add_theme_font_override("font", Salon.SERIF)
	node.add_theme_color_override("font_color",Color("f5e5c5"))
	return node

func flow_line(a: Vector2, b: Vector2) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array([a * BASE, b * BASE])
	line.default_color = Styles.color("metal").darkened(0.18)
	line.width = 1.2
	line.antialiased = true
	flow_layer.add_child(line)

# Keep held buttons, keyboard focus and their tweens alive during rapid edits.
# Rebuild only when the layout itself changes (including the all-in warning).
func refresh_draft_controls(stake: int) -> bool:
	if flow_layer == null or flow_layer.get_meta("bet_balance",-1) != session.balance: return false
	if flow_layer.get_meta("bet_tier",-1) != session.table_tier: return false
	if flow_layer.has_node("BetWarning") != (session.balance > 0 and stake == session.balance): return false
	var digits := amount_text(stake)
	var amount := flow_layer.get_node("DraftAmount") as Label
	amount.text = "%s 筹码" % digits
	amount.add_theme_font_size_override("font_size", 34 if digits.length() < 7 else 21)
	var all_in := flow_layer.get_node("AllIn") as Button
	all_in.disabled = not session.can_all_in()
	all_in.modulate = Color(.55,.55,.55) if all_in.disabled else Color.WHITE
	for value in preload("res://scripts/table_tiers.gd").denominations(session.table_tier):
		var chip := flow_layer.get_node("Chip" + str(value)) as Button
		chip.disabled = stake + int(value) > mini(session.balance, session.bet_limit())
		for child in chip.get_children():
			child.modulate = Color(.51,.51,.51) if chip.disabled else Color.WHITE
	for id in ["UndoChip", "ClearChips"]:
		var button := flow_layer.get_node(id) as Button
		button.disabled = session.draft.is_empty()
		var symbol: Node2D = button.get_meta("secondary_symbol")
		symbol.modulate = Color(.55,.55,.55) if button.disabled else Color.WHITE
	flow_layer.get_node("ConfirmBet").disabled = not session.can_confirm_bet()
	return true

func build_betting_layout() -> void:
	flow_layer.set_meta("bet_balance", session.balance)
	flow_layer.set_meta("bet_tier", session.table_tier)
	flow_text("可用筹码 %s" % amount_text(session.balance), Rect2(0.405, 0.481, 0.19, 0.042), 25)
	flow_text("本局下注", Rect2(0.435, 0.529, 0.13, 0.035), 22)
	flow_line(Vector2(0.421, 0.548), Vector2(0.461, 0.548))
	flow_line(Vector2(0.540, 0.548), Vector2(0.579, 0.548))
	var digits := amount_text(session.draft_total())
	var amount := flow_text("%s 筹码" % digits, Rect2(0.486, 0.609, 0.111, 0.050), 34 if digits.length() < 7 else 21)
	amount.name = "DraftAmount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var all_in_button := small_button("", Rect2(0.688, 0.601, 0.123, 0.070), session.all_in, flow_layer)
	all_in_button.name = "AllIn"
	all_in_button.disabled = not session.can_all_in()
	all_in_button.modulate = Color(0.55, 0.55, 0.55, 1) if all_in_button.disabled else Color.WHITE
	all_in_button.tooltip_text = "按可用余额及本桌投注上限下注，确认后才扣款"
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style: StyleBoxFlat = all_in_button.get_theme_stylebox(state).duplicate()
		style.set_corner_radius_all(30)
		style.bg_color = Color(Styles.color("surface"), 0.82) if state != "hover" else Styles.color("raised")
		style.border_color = GOLD.darkened(0.18)
		all_in_button.add_theme_stylebox_override(state, style)
	button_content(all_in_button, "ALL IN", preload("res://assets/ui/currency_chips_v2.png"), 23, 30, false, false, "全部筹码")
	var uses_all: bool = session.balance > 0 and session.draft_total() == session.balance
	var prompt := flow_text("押上这把后，您将没有可用筹码" if uses_all else "请选择下注", Rect2(0.29, 0.681, 0.42, 0.045), 23 if uses_all else 27, Color("e2c19b") if uses_all else CREAM)
	prompt.name = "BetWarning" if uses_all else "BetPrompt"
	if not uses_all:
		flow_line(Vector2(0.345, 0.704), Vector2(0.444, 0.704))
		flow_line(Vector2(0.556, 0.704), Vector2(0.655, 0.704))
	for i in 3:
		var denomination: int = preload("res://scripts/table_tiers.gd").denominations(session.table_tier)[i]
		var button := Motion.StableButton.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.85, 0.69, 0.39, 0.06) if state in ["hover", "focus"] else Color(0, 0, 0, 0)
			style.set_corner_radius_all(60)
			button.add_theme_stylebox_override(state, style)
		place(button, "Chip" + str(denomination), Rect2((665.0 + i * 148.0) / BASE.x, 685.0 / BASE.y, 119.0 / BASE.x, 118.0 / BASE.y), flow_layer)
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.pressed.connect(session.add_chip.bind(denomination))
		button.set_meta("quiet_click", true)
		Motion.bind_button(button)
		button.disabled = session.draft_total() + denomination > mini(session.balance,session.bet_limit())
		var icon := TextureRect.new()
		icon.texture = bj_chip_art(denomination)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 4
		icon.offset_right = -4
		icon.offset_top = 4
		icon.offset_bottom = -4
		var number := Label.new()
		number.text = str(denomination)
		number.add_theme_font_override("font", font)
		number.add_theme_font_size_override("font_size", preload("res://scripts/table_tiers.gd").chip_number_size(number.text, font, 25, 48.0))
		number.add_theme_color_override("font_color", ACTION_IVORY)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(number)
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		number.offset_top = -6
		number.offset_bottom = -6
		for child in button.get_children():
			child.modulate = Color(0.51, 0.51, 0.51, 1.0) if button.disabled else Color.WHITE
	var cancel := betting_secondary("取消下注", Rect2(0.141, 0.713, 0.086, 0.049), func():
		session.cancel_bet()
		return_requested.emit(), 0)
	cancel.name = "CancelBet"
	cancel.set_meta("quiet_click",true)
	cancel.button_down.connect(func(): Motion.sound(self,"back_home"))
	var undo := betting_secondary("撤销", Rect2(0.232, 0.713, 0.068, 0.049), session.undo_chip, 1, session.draft.is_empty())
	undo.name = "UndoChip"
	var clear := betting_secondary("清空", Rect2(0.305, 0.713, 0.068, 0.049), session.clear_chips, 2, session.draft.is_empty())
	clear.name = "ClearChips"
	var confirm := primary_round_button("确认下注　››", Rect2(1157.0 / BASE.x, 690.0 / BASE.y, 364.0 / BASE.x, 90.0 / BASE.y), session.confirm_bet)
	confirm.name = "ConfirmBet"
	confirm.add_theme_font_size_override("font_size", 36)
	confirm.add_theme_color_override("font_disabled_color",Color("c7b9af"))
	confirm.add_theme_color_override("font_pressed_color",Color("ffe2ae"))
	for state in ["normal","hover","pressed","disabled"]:
		var skin:=StyleBoxTexture.new()
		skin.texture=preload("res://assets/ui/bj_confirm_disabled.svg") if state=="disabled" else preload("res://assets/ui/bj_private_confirm.svg")
		skin.set_content_margin_all(4)
		skin.modulate_color=Color(1.16,1.13,1.09) if state=="hover" else (Color(.84,.84,.84) if state=="pressed" else Color.WHITE)
		confirm.add_theme_stylebox_override(state,skin)
	var focus:=StyleBoxFlat.new()
	focus.bg_color=Color.TRANSPARENT
	focus.border_color=Color("f1c784")
	focus.set_corner_radius_all(32)
	focus.set_border_width_all(2)
	confirm.add_theme_stylebox_override("focus",focus)
	confirm.disabled = not session.can_confirm_bet()
	if session.balance < 100:
		quiet_bet_button("前往金融", Rect2(0.72, 0.873, 0.14, 0.047), func(): finance_requested.emit()).name = "Recovery"

func bj_chip_art(value: int) -> Texture2D:
	if session.table_tier<2 and value in [100,500,1000]:
		return {100: preload("res://assets/ui/bj_chip_100.svg"), 500: preload("res://assets/ui/bj_chip_500.svg"), 1000: preload("res://assets/ui/bj_chip_1000.svg")}[value]
	return preload("res://scripts/table_tiers.gd").chip_texture(value,session.table_tier)

func betting_secondary(value: String, area: Rect2, callback: Callable, kind: int, unavailable: bool = false) -> Button:
	var button := quiet_bet_button("", area, callback)
	preload("res://scripts/game_header.gd").club_pill(button)
	button.set_meta("hover_scale", 1.008)
	button.disabled = unavailable
	var icon_slot := button_content(button, value, null, 22, 28, false, false)
	var icon := Node2D.new()
	icon.position = Vector2(14, 14)
	icon_slot.add_child(icon)
	button.set_meta("secondary_symbol", icon)
	var paths: Array = []
	if kind == 0:
		var circle := PackedVector2Array()
		for i in 33:
			var angle := TAU * i / 32.0
			circle.append(Vector2(cos(angle), sin(angle)) * 12)
		paths = [circle, PackedVector2Array([Vector2(-5,-5),Vector2(5,5)]), PackedVector2Array([Vector2(5,-5),Vector2(-5,5)])]
	elif kind == 1:
		paths = [PackedVector2Array([Vector2(-7,-8),Vector2(6,-8),Vector2(11,-4),Vector2(11,5),Vector2(5,10),Vector2(-4,10)]), PackedVector2Array([Vector2(-1,-14),Vector2(-9,-8),Vector2(-1,-2)])]
	else:
		paths = [PackedVector2Array([Vector2(-9,-8),Vector2(-7,12),Vector2(8,12),Vector2(10,-8)]), PackedVector2Array([Vector2(-12,-9),Vector2(13,-9)]), PackedVector2Array([Vector2(-4,-10),Vector2(-4,-15),Vector2(5,-15),Vector2(5,-10)]), PackedVector2Array([Vector2(-2,-4),Vector2(-2,7)]), PackedVector2Array([Vector2(4,-4),Vector2(4,7)])]
	for points_path in paths:
		var line := Line2D.new()
		line.points = points_path
		line.width = 2
		line.default_color = Styles.color("metal")
		line.antialiased = true
		icon.add_child(line)
	if unavailable:
		icon.modulate = Color(0.55, 0.55, 0.55, 1)
	return button

func build_result_layout() -> void:
	var formatter := preload("res://scripts/amount_format.gd")
	var dealer_points: int = session.total(session.dealer.cards).points
	result_text("%s点%s" % [dealer_points, " · 爆牌" if dealer_points > 21 else ""], Rect2(0.425, 0.515, 0.15, 0.026), 21)
	for i in 2:
		var npc: Dictionary = session.npcs[i]
		result_text("%s点 · %s" % [session.total(npc.cards).points, npc.result], Rect2(0.151 if i == 0 else 0.733, 0.568, 0.12, 0.035), 23)
	for side in [-1,1]:
		flow_line(Vector2(0.5 + side*0.096,0.61), Vector2(0.5 + side*0.142,0.61))
	result_text("本局下注", Rect2(0.231, 0.647, 0.16, 0.034), 20)
	var stake_label := result_text("%s 筹码" % formatter.number(int(session.player.stake)), Rect2(0.231, 0.683, 0.16, 0.04), 23)
	Typography.fit_line(stake_label, 23, 15)
	result_text("%s点" % session.total(session.player.cards).points, Rect2(0.584, 0.744, 0.061, 0.052), 28)
	var outcome: String = session.player.get("result", "")
	var returned := int(session.pending_result.get("returned", 0))
	var net := returned - int(session.player.stake)
	var tone := CREAM
	if outcome in ["赢", "Blackjack"]:
		tone = GOLD.lightened(0.18)
	elif outcome == "输":
		tone = Color("d9aaa3")
	var heading := result_text({"赢":"本局获胜", "输":"本局落败", "和":"本局平局", "Blackjack":"Blackjack"}.get(outcome, "本局结束"), Rect2(0.36, 0.558, 0.28, 0.105), 54)
	heading.name = "RoundResultHeadline"
	heading.modulate = Color.WHITE
	heading.add_theme_color_override("font_color", Color("f6e3bc") if outcome == "输" else tone)
	heading.pivot_offset = heading.size * 0.5
	heading.scale = Vector2.ONE * 1.075
	Motion.tween(heading, "result_emphasis").tween_property(heading, "scale", Vector2.ONE, 0.28)
	var net_text := "本局持平 · 0 筹码"
	if net > 0:
		net_text = "分得输家下注 +%s 筹码" % formatter.number(net) if outcome == "和" else "净赢 +%s 筹码" % formatter.number(net)
	elif net < 0:
		net_text = "净输 %s 筹码" % formatter.number(absi(net))
	var summary := result_text(net_text, Rect2(0.36, 0.658, 0.28, 0.045), 30)
	summary.name = "RoundNetResult"
	summary.add_theme_color_override("font_color", tone)
	Typography.fit_line(summary, 30, 16)
	result_text("实际返还", Rect2(0.609, 0.647, 0.16, 0.034), 20)
	var payout := result_text("%s 筹码" % formatter.number(returned), Rect2(0.609, 0.683, 0.16, 0.04), 23)
	Typography.fit_line(payout, 23, 15)
	build_next_round_button()

func build_next_round_button() -> void:
	var next_button := primary_round_button("再来一局", Rect2(0.405, 0.895, 0.19, 0.075), session.next_round)
	next_button.name = "NextRound"
	next_button.z_index = 110
	next_button.disabled = blackjack_fx.active

func quiet_bet_button(value: String, area: Rect2, callback: Callable) -> Button:
	var button := small_button(value, area, callback, flow_layer)
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_disabled_color", Color("7f7965"))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var surface := Styles.compact_button_skin(state)
		if state == "normal":
			surface.bg_color = Color("172923")
			surface.border_color = Color("938060")
		elif state == "disabled":
			surface.bg_color = Color("15211c")
			surface.border_color = Color("4f5443")
		button.add_theme_stylebox_override(state, surface)
	return button

func primary_round_button(value: String, area: Rect2, callback: Callable) -> Button:
	var button := small_button(value, area, callback, flow_layer)
	button.set_meta("quiet_click", true)
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_color_override("font_color", ACTION_IVORY)
	button.add_theme_color_override("font_hover_color", ACTION_IVORY)
	button.add_theme_color_override("font_disabled_color", Color("918170"))
	Salon.dress(button, Salon.RUBY)
	return button

func build_action_icon(index: int, button: Button) -> Array:
	var textures := [
		preload("res://assets/ui/hit.svg"),
		preload("res://assets/ui/stand.svg"),
		preload("res://assets/ui/double.svg"),
		preload("res://assets/ui/currency_chips_v2.png")
	]
	var icon := button_content(button, button.text, textures[index], 26, 38)
	icon.name = "ActionIcon" + str(index)
	return [icon]

func apply_frame(state: Dictionary) -> void:
	for seat in cards:
		assert(state[seat].size() == cards[seat].size())
		for i in cards[seat].size():
			cards[seat][i].set_card(state[seat][i])
	assert(state["dealer"][1].get("face_down", false))
	assert(not state["dealer"][1].has("rank"))
	points.text = state["points"]
	turn.text = state["turn"]

func capture_after_draw() -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var result := image.save_png(capture_path)
	print("CAPTURE ", capture_path, " ", image.get_size(), " error=", result)
	get_tree().quit(result)
