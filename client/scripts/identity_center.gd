extends Control

signal closed
signal finance_requested

const BASE := Vector2(1672, 941)
const Growth = preload("res://scripts/identity_growth.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const TIER_NAMES := ["新手宾客", "正式富户", "尊享大户", "顶富神豪"]
const TIER_SUBTITLES := ["新手场", "中级场", "老手场", "顶富场"]
const GOLD := Color("e4c17a")
const PALE_GOLD := Color("ffebbf")
const MUTED := Color("bcae91")
const GREEN := Color("103f32")

var wallet: Object
var ui_font: Font = preload("res://assets/club_ui_font.tres")
var stage: Control
var identity_label: Label
var next_label: Label
var status_label: Label
var body_label: Label
var ticket_label: Label
var action_button: Button
var recovery_button: Button
var recovery_details: Label
var recovery_total: Label
var stamp: Control
var notice_label: Label
var _busy := false
var _action_feedback := ""
var _certified_this_visit := false

func finish_close() -> void:
	closed.emit()
	queue_free()

func _ready() -> void:
	name = "IdentityCenter"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 120
	stage = Control.new()
	stage.name = "IdentityCenterStage"
	stage.size = BASE
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(stage)
	var dim := ColorRect.new()
	dim.name = "IdentityCenterDim"
	dim.color = Color(0.012, 0.021, 0.018, 0.86)
	dim.size = BASE
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.add_child(dim)
	var backdrop := ColorRect.new()
	backdrop.name = "IdentityCenterBackdropGlow"
	backdrop.position = Vector2(225, 82)
	backdrop.size = Vector2(1222, 770)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow_shader := Shader.new()
	glow_shader.code = "shader_type canvas_item; void fragment(){ vec2 p=UV*2.0-1.0; float r=exp(-dot(p*vec2(1.0,.82),p*vec2(1.0,.82))*2.1); COLOR=vec4(.52,.31,.10,.18*r); }"
	var glow_material := ShaderMaterial.new()
	glow_material.shader = glow_shader
	backdrop.material = glow_material
	stage.add_child(backdrop)
	_build_panel()
	_fit()
	get_viewport().size_changed.connect(_fit)
	refresh()

func configure(source_wallet: Object, font_override: Font = null) -> void:
	wallet = source_wallet
	if font_override != null:
		ui_font = font_override
	if is_node_ready():
		refresh()

func _build_panel() -> void:
	# Raised emerald panel with a restrained double-line brass edge.
	var shadow := _panel(Rect2(303, 116, 1066, 706), Color("0a1714"), Color(0.02, 0.01, 0.006, 0.68), 34, 16)
	shadow.name = "IdentityCenterShadow"
	shadow.position += Vector2(0, 10)
	var frame := _panel(Rect2(303, 116, 1066, 706), Color("163c31"), Color("c69b54"), 34, 0)
	frame.name = "IdentityCenterFrame"
	var inner := _panel(Rect2(316, 129, 1040, 680), Color("12352c"), Color("72572f"), 28, 0)
	inner.name = "IdentityCenterInnerFrame"
	var top_rule := ColorRect.new()
	top_rule.position = Vector2(364, 184)
	top_rule.size = Vector2(946, 2)
	top_rule.color = Color("9e7948")
	stage.add_child(top_rule)
	var close := _button("关闭认证中心", Rect2(1278, 132, 48, 48), "×", Color("30261a"), 25)
	close.name = "IdentityCenterClose"
	close.pressed.connect(func(): Motion.dismiss(self, finish_close))
	var header := _label("身份认证中心", Rect2(382, 139, 865, 48), 34, PALE_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	header.name = "IdentityCenterTitle"
	var medallion := TextureRect.new()
	medallion.name = "IdentityCenterMedallion"
	medallion.texture = preload("res://assets/ui/nav_hall_v2.png")
	medallion.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	medallion.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	medallion.position = Vector2(355, 220)
	medallion.size = Vector2(250, 250)
	medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(medallion)
	var seal_line := ColorRect.new()
	seal_line.position = Vector2(417, 492)
	seal_line.size = Vector2(128, 2)
	seal_line.color = Color("937247")
	stage.add_child(seal_line)
	var current_caption := _label("当前身份", Rect2(373, 507, 216, 31), 18, MUTED)
	current_caption.name = "IdentityCurrentCaption"
	identity_label = _label("新手宾客", Rect2(348, 539, 266, 49), 31, PALE_GOLD)
	identity_label.name = "IdentityCurrentStage"
	next_label = _label("新手场 · 轻装启程", Rect2(350, 589, 262, 29), 17, GOLD)
	next_label.name = "IdentityCurrentRoom"
	var note := _label("完成真实对局\n开启更高阶段席位", Rect2(354, 637, 258, 70), 18, MUTED)
	note.name = "IdentityCenterAsideNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var line := ColorRect.new()
	line.position = Vector2(643, 222)
	line.size = Vector2(1, 500)
	line.color = Color("785f3b")
	stage.add_child(line)
	var path_caption := _label("身份晋阶", Rect2(683, 185, 249, 37), 20, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	path_caption.name = "IdentityProgressCaption"
	_build_path()
	status_label = _label("认证准备中", Rect2(683, 323, 572, 45), 27, PALE_GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	status_label.name = "IdentityCenterStatus"
	body_label = _label("完成真实对局并积累阶段经历后，即可申请下一身份。认证只核验资金能力，不扣除本金。", Rect2(683, 373, 572, 61), 17, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	body_label.name = "IdentityCenterDescription"
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ticket_label = _label("门票状态：尚未获得", Rect2(683, 437, 572, 32), 17, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	ticket_label.name = "IdentityTicketStatus"
	var separator := ColorRect.new()
	separator.position = Vector2(683, 475)
	separator.size = Vector2(572, 1)
	separator.color = Color("604f35")
	stage.add_child(separator)
	var privacy := _label("通过后解锁场次与兑换档位。认证核验资金，退回时保留门票。", Rect2(683, 483, 572, 54), 16, MUTED, HORIZONTAL_ALIGNMENT_LEFT)
	privacy.name = "IdentityCenterPrivacy"
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_stamp()
	action_button = _button("ApplyIdentity", Rect2(684, 555, 272, 58), "提交认证申请", GREEN, 20)
	action_button.name = "IdentityApplyButton"
	action_button.pressed.connect(_apply)
	recovery_button = _button("ClaimRecovery", Rect2(975, 555, 280, 58), "领取本阶段恢复礼", Color("4c3721"), 18)
	recovery_button.name = "IdentityRecoveryButton"
	recovery_button.pressed.connect(func(): finance_requested.emit())
	recovery_button.icon = preload("res://assets/ui/currency_cash_v2.png")
	recovery_button.add_theme_constant_override("icon_max_width", 25)
	recovery_button.add_theme_constant_override("h_separation", 7)
	recovery_details = _label("", Rect2(975, 615, 280, 25), 15, PALE_GOLD)
	recovery_details.name = "IdentityRecoveryDaily"
	recovery_total = _label("", Rect2(975, 640, 280, 23), 14, MUTED)
	recovery_total.name = "IdentityRecoveryTotal"
	var recovery_clock := Timer.new()
	recovery_clock.wait_time = 1.0
	recovery_clock.autostart = true
	recovery_clock.timeout.connect(_refresh_recovery)
	add_child(recovery_clock)
	notice_label = _label("", Rect2(683, 667, 572, 28), 17, Color("f5cf8c"), HORIZONTAL_ALIGNMENT_LEFT)
	notice_label.name = "IdentityActionFeedback"
	var footer := _label("最高身份与成长记录会持续保留", Rect2(683, 699, 572, 29), 14, Color("897b62"), HORIZONTAL_ALIGNMENT_LEFT)
	footer.name = "IdentityCenterFooter"

func _build_path() -> void:
	var xs := [710.0, 888.0, 1066.0, 1244.0]
	var route := Line2D.new()
	route.name = "IdentityTierPathLine"
	route.add_point(Vector2(xs[0], 251))
	route.add_point(Vector2(xs[3], 251))
	route.width = 3.0
	route.default_color = Color("6e5a3c")
	route.antialiased = true
	stage.add_child(route)
	for i in 4:
		var node := Control.new()
		node.name = "IdentityTierNode%d" % i
		node.position = Vector2(xs[i] - 18, 233)
		node.size = Vector2(36, 36)
		node.set_meta("tier", i)
		node.draw.connect(func():
			var tier := int(node.get_meta("tier"))
			var is_current: bool = identity_label != null and identity_label.text == TIER_NAMES[tier]
			var is_reached: bool = false
			if wallet != null:
				var state: Variant = wallet.get("identity_profile")
				if state is Dictionary and Growth.valid(state):
					is_reached = tier <= int(state.highest)
			var fill := Color("f2d28c") if is_current else (Color("a5834c") if is_reached else Color("33453a"))
			node.draw_circle(Vector2(18,18), 15, Color("191b13"))
			node.draw_circle(Vector2(18,18), 12, fill)
			if is_current:
				node.draw_arc(Vector2(18,18), 16, 0, TAU, 48, Color("ffedbe"), 2.0, true)
		)
		stage.add_child(node)
		var tier_label := _label(TIER_NAMES[i], Rect2(xs[i]-77, 273, 154, 29), 15, MUTED)
		tier_label.name = "IdentityTierName%d" % i
		tier_label.set_meta("tier", i)

func _build_stamp() -> void:
	stamp = Control.new()
	stamp.name = "IdentityCertificationSeal"
	stamp.position = Vector2(1005, 609)
	stamp.size = Vector2(96, 96)
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.modulate = Color(1, 1, 1, 0)
	stamp.draw.connect(func():
		stamp.draw_circle(Vector2(48,48), 42, Color(0.56,0.14,0.09,0.16))
		stamp.draw_arc(Vector2(48,48), 39, 0, TAU, 64, Color("e0ac54"), 3.0, true)
		stamp.draw_arc(Vector2(48,48), 33, 0, TAU, 64, Color("f0ce83"), 1.2, true)
		stamp.draw_colored_polygon(PackedVector2Array([Vector2(48,11),Vector2(55,35),Vector2(79,35),Vector2(60,50),Vector2(67,75),Vector2(48,60),Vector2(29,75),Vector2(36,50),Vector2(17,35),Vector2(41,35)]), Color("cf9d49"))
	)
	stage.add_child(stamp)

func _fit() -> void:
	if not is_instance_valid(stage):
		return
	var viewport := get_viewport_rect().size
	var factor := minf(viewport.x / BASE.x, viewport.y / BASE.y)
	stage.scale = Vector2.ONE * factor
	stage.position = (viewport - BASE * factor) * 0.5

func refresh() -> void:
	if wallet == null or not is_instance_valid(wallet):
		_set_unavailable()
		return
	var state: Variant = wallet.get("identity_profile")
	if not state is Dictionary or not Growth.valid(state):
		_set_unavailable()
		return
	var view: Dictionary = Growth.public_view(state)
	identity_label.text = str(view.identity)
	var current_index := TIER_NAMES.find(str(view.identity))
	current_index = maxi(0, current_index)
	next_label.text = TIER_SUBTITLES[current_index] + " · " + ("最高阶段" if current_index == 3 else "当前认证阶段")
	for i in 4:
		var node := stage.get_node_or_null("IdentityTierNode%d" % i)
		if node != null: node.queue_redraw()
		var tier_name := stage.get_node_or_null("IdentityTierName%d" % i) as Label
		if tier_name != null:
			tier_name.add_theme_color_override("font_color", PALE_GOLD if i == current_index else MUTED)
	var ticket := str(view.get("ticket", "missing"))
	var application := str(view.get("application", "none"))
	var target := str(view.get("next", ""))
	if target.is_empty():
		status_label.text = "四阶段认证已全部完成"
		body_label.text = "您已获得顶富神豪身份。已解锁场次和权益继续保留，成长记录也会持续保存。"
		ticket_label.text = "当前状态：顶富神豪"
		action_button.text = "已达最高身份"
		action_button.disabled = true
	else:
		action_button.disabled = _busy or ticket != "available"
		action_button.text = "提交认证申请" if ticket == "available" else "继续积累本阶段经历"
		if ticket == "available":
			status_label.text = "认证门票已取得 · 可申请「%s」" % target
			body_label.text = "提交后将核验当前资金能力与已保存的真实牌局经历。达到条件即通过；若暂未达到，门票保留，可继续成长后再申请。"
			ticket_label.text = "门票状态：可申请 · 核验不扣本金"
		elif current_index < int(state.highest):
			status_label.text = "恢复认证阶段"
			body_label.text = "当前阶段低于历史最高身份。继续完成本阶段真实结算，可逐步恢复已取得的最高身份。"
			ticket_label.text = "成长记录：历史最高身份「%s」" % str(view.get("highest", TIER_NAMES[current_index]))
		else:
			status_label.text = "稳步积累，下一席位正在等待您"
			body_label.text = "完成真实对局并积累阶段经历后，系统会发放认证门票。不同玩法均可成长，不要求连胜或稀有牌型。"
			ticket_label.text = "下一阶段门票（%s）：尚未获得" % target
			if application == "returned":
				status_label.text = "本次申请暂缓 · 门票仍为您的资产"
				body_label.text = "当前资金或阶段经历暂未达到认证要求。继续正常游玩后可再次申请，认证不会扣除本金，也不会清除成长记录。"
				ticket_label.text = "门票状态：保留 · 可继续积累后重试"
		var notice := str(view.get("notice", ""))
		if notice == "reminder":
			notice_label.text = "温馨提示：最近多在较低阶段活动，回到当前场次完成对局可保持身份活跃。"
		elif notice == "review":
			notice_label.text = "身份活跃度待复核 · 回到当前阶段完成结算可恢复活跃。"
		elif notice == "demoted":
			notice_label.text = "身份阶段已调整，历史最高身份与成长记录继续保留。"
		else:
			notice_label.text = ""
	_refresh_recovery()
	if not _action_feedback.is_empty():
		notice_label.text = _action_feedback
	if _certified_this_visit:
		action_button.disabled = false
		action_button.text = "返回大厅"
	if wallet.has_signal("changed"):
		if not wallet.changed.is_connected(refresh):
			wallet.changed.connect(refresh)

func _refresh_recovery() -> void:
	var available := is_instance_valid(wallet) and wallet.has_method("cash_recovery_status")
	recovery_button.visible = available
	recovery_details.visible = available
	recovery_total.visible = available
	if not available:
		return
	var offer: Dictionary = wallet.call("cash_recovery_status")
	recovery_button.text = "前往金融领取补助"
	recovery_button.disabled = _busy
	recovery_details.text = "今日剩余 %d/1 · 每日 00:00 刷新" % int(offer.daily_left)
	recovery_total.text = "累计剩余 %d/%d · 北京时间" % [int(offer.total_left), int(offer.total_limit)]


func _set_unavailable() -> void:
	if is_instance_valid(identity_label): identity_label.text = "暂时无法读取"
	if is_instance_valid(status_label): status_label.text = "身份数据尚未准备好"
	if is_instance_valid(body_label): body_label.text = "请稍后重新打开认证中心。玩家余额与存档不会因页面显示而改变。"
	if is_instance_valid(ticket_label): ticket_label.text = "成长信息暂不可用"
	if is_instance_valid(action_button): action_button.disabled = true
	if is_instance_valid(recovery_button): recovery_button.visible = false

func _apply() -> void:
	if _certified_this_visit:
		closed.emit()
		queue_free()
		return
	if _busy or wallet == null or not wallet.has_method("apply_identity"):
		_show_feedback("认证服务暂不可用，请稍后再试。")
		return
	_busy = true
	action_button.disabled = true
	_show_feedback("正在核验席位资料…")
	await get_tree().create_timer(.28).timeout
	var result: Variant = wallet.call("apply_identity")
	if result is Dictionary:
		match str(result.get("result", "")):
			"passed":
				_certified_this_visit = true
				_show_stamp("身份认证通过 · 新席位已签发")
			"returned":
				_show_feedback("本次暂未通过，认证门票已为您保留。")
			_:
				_show_feedback("申请未能保存，余额和认证状态保持原样。")
	elif result is bool and result:
		_show_stamp("身份认证通过 · 新席位已签发")
	else:
		_show_feedback("申请未能完成，余额和认证状态保持原样。")
	_busy = false
	refresh()

func _show_stamp(message: String) -> void:
	_show_feedback(message)
	stamp.scale = Vector2(1.65, 1.65)
	stamp.modulate = Color(1, 1, 1, 0)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(stamp, "scale", Vector2.ONE, .34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(stamp, "modulate", Color.WHITE, .2)
	await tween.finished
	if is_instance_valid(stamp):
		var pulse := create_tween()
		pulse.tween_property(stamp, "scale", Vector2(1.07, .97), .12)
		pulse.tween_property(stamp, "scale", Vector2.ONE, .16)

func _show_feedback(message: String) -> void:
	_action_feedback = message
	if is_instance_valid(notice_label):
		notice_label.text = message

func _label(value: String, bounds: Rect2, size_px: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var node := Label.new()
	node.text = value
	node.position = bounds.position
	node.size = bounds.size
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", ui_font)
	node.add_theme_font_size_override("font_size", size_px)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.04, 0.025, 0.01, 0.85))
	node.add_theme_constant_override("shadow_offset_y", 2)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(node)
	return node

func _panel(bounds: Rect2, fill: Color, edge: Color, radius: int, shadow_size: int) -> Panel:
	var node := Panel.new()
	node.position = bounds.position
	node.size = bounds.size
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0,0,0,.54)
	style.shadow_size = shadow_size
	style.shadow_offset = Vector2(0, 7)
	node.add_theme_stylebox_override("panel", style)
	stage.add_child(node)
	return node

func _button(node_name: String, bounds: Rect2, caption: String, fill: Color, font_size: int) -> Button:
	var button := Motion.StableButton.new()
	button.name = node_name
	button.position = bounds.position
	button.size = bounds.size
	button.text = caption
	button.add_theme_font_override("font", ui_font)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", PALE_GOLD)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color("b8ab8e"))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = fill.lightened(.14) if state == "hover" else (fill.darkened(.20) if state == "pressed" else fill)
		if state == "focus": style.draw_center = false
		if state == "disabled": style.bg_color = fill.darkened(.23)
		style.border_color = Color("d6b36d") if state != "disabled" else Color("635a45")
		style.set_border_width_all(2 if state != "disabled" else 1)
		style.set_corner_radius_all(15)
		style.shadow_color = Color(0,0,0,.35)
		style.shadow_size = 5 if state == "normal" else 2
		style.content_margin_left = 14
		style.content_margin_right = 14
		button.add_theme_stylebox_override(state, style)
	if node_name in ["ApplyIdentity", "ClaimRecovery"]:
		var texture: Texture2D = preload("res://assets/slots/button_jade.svg") if node_name == "ApplyIdentity" else preload("res://assets/ui/lobby_balance_chips.svg")
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var plaque := StyleBoxTexture.new()
			plaque.texture = texture
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				plaque.set_texture_margin(side, 16)
				plaque.set_content_margin(side, 14 if side in [SIDE_LEFT, SIDE_RIGHT] else 0)
			match state:
				"hover": plaque.modulate_color = Color(1.12, 1.08, 1.03)
				"pressed", "hover_pressed": plaque.modulate_color = Color("d2c3ad")
				"disabled": plaque.modulate_color = Color("8b8880")
			button.add_theme_stylebox_override(state, plaque)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	Motion.bind_button(button)
	stage.add_child(button)
	return button
