extends Control

const BASE := Vector2(1672, 941)
const GOLD := Color("e8c480")
const INK := Color("fff0cf")
const HELP := [
	["大厅与钱包", "从大厅选择 21 点、猜大小、老虎机或斗地主。前三种使用筹码，斗地主使用游戏内现金。新手从新手场开始，投注由你自己决定。"],
	["任务、活动与余额", "任务和活动各有自己的进度和可领奖励。商城可用现金换筹码，或以钻石换现金。筹码或现金不足时，可前往底栏「金融」查看补助。"],
	["四个身份", "新手宾客 → 正式富户 → 尊享大户 → 顶富神豪。大厅左侧可打开认证中心。正常游玩、保留一些资金，并在与你身份对应的阶段多完成几局，有助于取得下一阶段门票。"],
	["提交认证", "取得门票后，在认证中心点击提交。通过会签发新席位，开放对应场次和商城档位。暂未通过时门票仍在，可继续积累资金和当前阶段经历后再申请。核验不会扣除本金。"],
	["维持身份", "长期只在低阶段完成有效对局，可能收到提醒、资格复核或降级。休息、取消下注和未结算退出均不累计。回到当前阶段游玩可以恢复活跃；降级后仍保留历史最高身份与余额。"],
]

var app: Control
var mode := ""
var page := 0
var card: Panel
var progress_label: Label
var title: Label
var detail: Label
var next: Button
var skip: Button
var hole := Rect2()
var modal_guide := false
var light_touch := false
var display_key := ""
var outline: StyleBoxFlat

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 400
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outline = style(Color.TRANSPARENT, GOLD, 2)
	outline.set_corner_radius_all(9)
	outline.shadow_color = Color(.83, .62, .26, .30)
	outline.shadow_size = 4
	card = Panel.new()
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", style(Color("12372d"), GOLD, 2))
	add_child(card)
	progress_label = label(15, Color("bc9a65"))
	progress_label.position = Vector2(25, 11)
	progress_label.size = Vector2(416, 24)
	title = label(28, GOLD)
	title.position = Vector2(24, 36)
	title.size = Vector2(418, 47)
	detail = label(20, INK)
	detail.position = Vector2(25, 82)
	detail.size = Vector2(416, 125)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_constant_override("line_spacing", -2)
	next = button("GuideNext", Vector2(256, 202), primary)
	skip = button("GuideSkip", Vector2(24, 202), secondary)
	hide()

func style(background: Color, border: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(17)
	box.shadow_color = Color(0, 0, 0, .44)
	box.shadow_size = 9
	return box

func label(pixels: int, ink: Color) -> Label:
	var item := Label.new()
	item.add_theme_font_size_override("font_size", pixels)
	item.add_theme_color_override("font_color", ink)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(item)
	return item

func button(node_name: String, at: Vector2, action: Callable) -> Button:
	var item := preload("res://scripts/ui_motion.gd").control()
	item.name = node_name
	item.position = at
	item.size = Vector2(185, 48)
	item.add_theme_font_size_override("font_size", 21)
	item.add_theme_stylebox_override("normal", style(Color("224c3b"), Color("b08c51"), 1))
	item.add_theme_stylebox_override("hover", style(Color("37634d"), GOLD, 2))
	item.add_theme_stylebox_override("pressed", style(Color("10281f"), GOLD, 1))
	if node_name == "GuideNext":
		item.add_theme_stylebox_override("normal", style(Color("b78c46"), Color("e9c781"), 1))
		item.add_theme_stylebox_override("hover", style(Color("d7ad65"), Color("ffe4a3"), 2))
		item.add_theme_color_override("font_color", Color("21180e"))
		item.add_theme_color_override("font_hover_color", Color("21180e"))
	else:
		item.add_theme_stylebox_override("normal", style(Color("142e26"), Color("675a40"), 1))
	item.pressed.connect(action)
	card.add_child(item)
	return item

func open_help() -> void:
	mode = "help"
	page = 0

func event(expected: int) -> void:
	var state: Dictionary = app.session.tutorial_progress
	if mode.is_empty() and not state.skipped and state.step == expected:
		update_progress(expected + 1, false, false)

func update_progress(step: int, skipped: bool, seen: bool) -> bool:
	if app.session.save_tutorial_progress(step, skipped, seen):
		return true
	app.show_notice("教程进度保存失败，可稍后重试")
	return false

func primary() -> void:
	var state: Dictionary = app.session.tutorial_progress
	if mode == "offer":
		mode = "help"
		page = 2
	elif mode == "help":
		if page < HELP.size() - 1:
			page += 1
		elif state.version_seen or update_progress(int(state.step), state.skipped, true):
			mode = ""
	elif state.step in [0, 8]:
		update_progress(int(state.step) + 1, false, state.step == 8)

func secondary() -> void:
	var state: Dictionary = app.session.tutorial_progress
	if mode == "help" and state.version_seen:
		mode = ""
	elif mode in ["help", "offer"]:
		if update_progress(int(state.step), state.skipped, true):
			mode = ""
	else:
		update_progress(int(state.step), true, true)

func _process(_delta: float) -> void:
	if app == null or not is_instance_valid(app.current) or is_instance_valid(app.welcome_overlay) or is_instance_valid(app.modal) or app.current.has_node("IdentityCenter"):
		hide()
		return
	var state: Dictionary = app.session.tutorial_progress
	var lobby: bool = app.current.name == "Lobby" or app.current.has_node("LobbySafeComposition")
	if app.session.save_blocked and mode.is_empty():
		hide()
		return
	if mode.is_empty() and state.step == 9 and not state.version_seen and lobby:
		mode = "offer"
	if mode == "offer":
		if not lobby:
			hide()
			return
		present("身份成长已开放", "大厅左侧新增四阶段身份认证。可先看看如何拿门票和解锁场次，再按自己的节奏游玩。", "查看认证说明", "暂不查看", Rect2(), true)
		return
	if mode == "help":
		var description: String = HELP[page][1]
		if page == 3:
			var identity: Dictionary = app.session.identity_profile
			var target := str(int(identity.current) + 1)
			var result := "下一阶段门票尚未获得。"
			if int(identity.current) == 3:
				result = "当前已达到最高身份。"
			elif identity.applications.get(target) == "returned" and identity.tickets.get(target) == "available":
				result = "上次申请已退回，门票仍可使用。"
			elif identity.tickets.get(target) == "available":
				result = "已有可提交的认证门票。"
			description += "\n当前记录：" + result
		present(HELP[page][0], description, "完成" if page == HELP.size() - 1 else "下一页", "关闭说明", Rect2(), true)
		return
	if state.skipped or state.step >= 9:
		hide()
		return
	var step: int = state.step
	var target_name := ""
	var heading := ""
	var body := ""
	match step:
		0:
			heading = "先认识你的钱包"
			body = "筹码用于 21 点、猜大小和老虎机；现金用于斗地主。这里能查看余额。"
			target_name = "LobbyCashSegment"
		1:
			heading = "挑一种玩法"
			body = "点击 21 点、老虎机、斗地主或猜大小。高亮只标出演示入口，你可以自由选择。"
			target_name = "GameEntry0"
		2:
			heading = "进入新手场"
			body = "选择新手场。进入牌桌不会替你下注。"
			target_name = "Difficulty0"
		3:
			heading = "按自己的节奏完成一局"
			body = "自行选择操作和金额，等牌桌结算后继续。暂时不想游玩，也可以跳过。"
			for name in ["StartRound", "SlotStart", "DiceConfirm", "ConfirmBet"]:
				if app.current.find_child(name, true, false) != null:
					target_name = name
					break
			var confirm := app.current.find_child("ConfirmBet", true, false) as Button
			if is_instance_valid(confirm) and confirm.is_visible_in_tree():
				if confirm.disabled:
					heading = "先选择筹码"
					body = "点击下方任意可用筹码。达到本桌最低下注后，「确认下注」才会亮起，金额由你决定。"
					target_name = ""
					for amount in app.session.Tables.denominations(app.session.table_tier):
						var chip := app.current.find_child("Chip" + str(amount), true, false) as Button
						if is_instance_valid(chip) and chip.is_visible_in_tree() and not chip.disabled:
							target_name = chip.name
							break
				else:
					heading = "现在可以确认下注"
					body = "可以继续调整筹码，也可以确认下注。完成本局结算后，教程会自动继续。"
		4:
			heading = "查看每日任务"
			body = "打开任务页，看看今天能通过哪些真实对局积累活跃度。"
			target_name = "OpenTasks"
		5:
			heading = "看看今日活动"
			body = "活动有各自的目标和阶段奖励。达成后按需领取。"
			target_name = "OpenActivities"
		6:
			heading = "认识商城与余额补充"
			body = "打开商城看看兑换档位。筹码和现金补助集中在底栏「金融」。"
			target_name = "Navigation3"
		7:
			heading = "打开身份认证中心"
			body = "大厅左侧就是认证入口。积累游戏内资金和当前阶段的实际对局后，有机会取得下一张门票。"
			target_name = "OpenIdentityCenter"
		8:
			heading = "可以自由探索了"
			body = "完成引导可领取经典牌组、3 天记牌器、1 个王炸磁铁和 4,888 筹码。"
	if not lobby and step in [0, 1, 4, 5, 6, 7, 8]:
		heading = "回大厅继续引导"
		body = "先按自己的节奏操作，回到大厅后会继续当前步骤。"
		target_name = ""
	if lobby and step in [2, 3]:
		heading = "继续未完成的牌桌步骤"
		body = "选择任一玩法并进入新手场。已完成的有效结算会自动记录。"
		target_name = "GameEntry0"
	var target_control := app.current.find_child(target_name, true, false) as Control if not target_name.is_empty() else null
	var target_rect := Rect2()
	if is_instance_valid(target_control) and target_control.is_visible_in_tree() and not (target_control is BaseButton and target_control.disabled):
		target_rect = target_control.get_global_rect().grow(6)
		if step == 0:
			var chips := app.current.find_child("LobbyChipBalance", true, false) as Control
			if is_instance_valid(chips):
				target_rect = target_rect.merge((chips.get_parent() as Control).get_global_rect().grow(6))
	present(heading, body, "完成" if step == 8 else ("继续" if step == 0 and lobby else ""), "跳过教程", target_rect, false)

func present(heading: String, body: String, advance: String, dismiss: String, target: Rect2, centered: bool) -> void:
	show()
	modal_guide = centered
	light_touch = not centered and int(app.session.tutorial_progress.step) == 3
	mouse_filter = Control.MOUSE_FILTER_STOP if modal_guide else Control.MOUSE_FILTER_IGNORE
	card.mouse_filter = Control.MOUSE_FILTER_STOP if modal_guide else Control.MOUSE_FILTER_IGNORE
	var key := heading + body + advance + dismiss
	if display_key != key:
		display_key = key
		preload("res://scripts/ui_motion.gd").arrive(title, Vector2(0,5),.12)
		var step := int(app.session.tutorial_progress.step)
		progress_label.text = "玩法与认证帮助  ·  %d / %d" % [page + 1, HELP.size()] if mode == "help" else ("回归指引" if mode == "offer" else "新手引导  ·  %d / 9" % (step + 1))
		title.text = heading
		detail.text = body
		next.text = advance
		next.visible = not advance.is_empty()
		skip.text = dismiss
	var ratio := size / BASE
	card.scale = Vector2.ONE * minf(ratio.x, ratio.y)
	card.size = Vector2(540, 316) if centered else Vector2(466, 280)
	title.size.x = card.size.x - 48
	detail.size = Vector2(card.size.x - 50, 167 if centered else 125)
	skip.position.y = card.size.y - 67
	next.position = Vector2(card.size.x - 209, skip.position.y)
	var origin := Vector2(90, 290)
	if centered:
		origin = Vector2(566, 311)
	elif light_touch:
		origin = Vector2(28, 108)
	elif target.has_area() and target.get_center().x < size.x * .37:
		origin = Vector2(274, 167) if int(app.session.tutorial_progress.step) == 0 else Vector2(510, 238)
	card.position = origin * ratio
	hole = target.intersection(Rect2(Vector2.ZERO, size))
	queue_redraw()

func _has_point(point: Vector2) -> bool:
	return modal_guide and Rect2(Vector2.ZERO, size).has_point(point)

func _draw() -> void:
	if not is_instance_valid(card):
		return
	var dim := Color(0.015, 0.021, 0.018, .53)
	if hole.has_area() and light_touch:
		draw_style_box(outline, hole)
	elif hole.has_area():
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, maxf(0, hole.position.y))), dim)
		draw_rect(Rect2(0, hole.end.y, size.x, maxf(0, size.y - hole.end.y)), dim)
		draw_rect(Rect2(0, hole.position.y, maxf(0, hole.position.x), hole.size.y), dim)
		draw_rect(Rect2(hole.end.x, hole.position.y, maxf(0, size.x - hole.end.x), hole.size.y), dim)
		draw_style_box(outline, hole)
		var source := (card.position + card.size * card.scale * .5)
		var destination := hole.get_center()
		var direction := (destination - source).normalized()
		var radius := minf(hole.size.x / maxf(absf(direction.x), .001), hole.size.y / maxf(absf(direction.y), .001)) * .5
		var tip := destination - direction * (radius + 8.0)
		var tail := tip - direction * 45.0
		draw_line(tail, tip, GOLD, 3, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - direction * 13 + direction.orthogonal() * 7, tip - direction * 13 - direction.orthogonal() * 7]), GOLD)
	elif mode in ["offer", "help"]:
		draw_rect(Rect2(Vector2.ZERO, size), dim)
