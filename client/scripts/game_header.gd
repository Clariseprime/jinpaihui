extends RefCounted

# One source for the approved lobby utility controls and all game home buttons.
const BASE := Vector2(1672,941)
const Motion = preload("res://scripts/ui_motion.gd")
const Badge = preload("res://scripts/reward_badge.gd")

static func build(view: Control, home: bool = true, extras: bool = true, parent: Control = null, blackjack_skin: bool = false) -> Button:
	var layer := Control.new()
	layer.name = "SharedGameHeader"
	layer.size = BASE
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 20
	(parent if parent != null else view.stage).add_child(layer)
	var back: Button
	if home:
		back = home_button(view,func(): view.return_requested.emit(),layer,blackjack_skin)
	if extras and not home:
		var activity: Button = view.hit_area("OpenActivities", rect(Rect2(1180, 22, 132, 64)), view.activity_requested.emit)
		activity.reparent(layer, false)
		bare(activity)
		Motion.bind_icon_feedback(activity, view.button_content(activity, "活动", preload("res://assets/ui/top_gift_v2.png"), 26, 46, false, false))
		activity.tooltip_text = "查看活动"
		if is_instance_valid(view.session):
			var wallet: Node = view.session
			Badge.watch(activity, wallet, func(): return wallet.activity_reward_counts().reduce(func(sum, n): return sum + n, 0))
	task_button(view, Rect2(1271, 18, 158, 55) if blackjack_skin else Rect2(1322, 22, 132, 64), layer)
	var settings: Button = view.hit_area("OpenSettings",rect(Rect2(1492, 18, 159, 55) if blackjack_skin else Rect2(1482,25,146,54)),func(): view.settings_requested.emit())
	settings.reparent(layer,false)
	bare(settings)
	var background := TextureRect.new()
	background.name = "SettingsPlate"
	background.texture = preload("res://assets/ui/top_settings_plate_v2.svg")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.size = Vector2(146,54)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.z_index = -1
	settings.add_child(background)
	if blackjack_skin:
		background.hide()
		club_pill(settings)
	settings.add_theme_color_override("font_color",view.CREAM)
	Motion.bind_icon_feedback(settings, view.button_content(settings,"设置",preload("res://assets/ui/top_settings_v2.png"),24,37,false,false))
	settings.get_node("ButtonContent").z_index = 1
	settings.tooltip_text = "设置"
	return back

static func task_button(view: Control, bounds: Rect2, parent: Control = null, vertical: bool = false) -> Button:
	var button: Button = view.hit_area("OpenTasks", rect(bounds), view.tasks_requested.emit)
	if parent != null:
		button.reparent(parent, false)
	bare(button)
	var icon: TextureRect = view.button_content(button, "任务", preload("res://assets/ui/top_tasks_v2.png"), 17 if vertical else 26,
		40 if vertical else 46, vertical, false)
	Motion.bind_icon_feedback(button, icon)
	button.tooltip_text = "每日任务"
	if is_instance_valid(view.session):
		Badge.watch(button, view.session, view.session.daily_reward_count)
	return button

static func home_button(view: Control, callback: Callable, parent: Control, blackjack_skin: bool = false) -> Button:
	var back: Button = view.hit_area("BackToLobby",rect(Rect2(22, 17, 157, 58) if blackjack_skin else Rect2(32,12,92,93)),callback)
	back.reparent(parent,false)
	bare(back)
	Motion.bind_icon_feedback(back, view.button_content(back,"首页",preload("res://assets/ui/nav_hall_v2.png"),24 if blackjack_skin else 18,36 if blackjack_skin else 56,not blackjack_skin,false))
	back.find_child("ContentGroup",true,false).add_theme_constant_override("separation", 10 if blackjack_skin else 2)
	back.set_meta("quiet_click",true)
	back.tooltip_text = "返回首页"
	back.button_down.connect(func(): Motion.sound(view,"back_home"))
	return back

static func rect(pixels: Rect2) -> Rect2:
	return Rect2(pixels.position/BASE,pixels.size/BASE)

static func bare(button: Button) -> void:
	for state in ["normal","hover","pressed","focus","disabled"]:
		button.add_theme_stylebox_override(state,StyleBoxEmpty.new())

static func club_pill(button: Button, wine: bool = false) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		var fill := Color("591522") if wine else Color("162b24")
		if state == "hover":
			fill = fill.lightened(0.12)
		elif state == "pressed":
			fill = fill.darkened(0.26)
		elif state == "disabled":
			fill = Color("393732")
		box.bg_color = Color.TRANSPARENT if state == "focus" else fill
		box.border_color = Color("ffe5a6") if state in ["hover", "focus"] else Color("d2a366")
		box.set_border_width_all(2 if state != "disabled" else 1)
		box.set_corner_radius_all(30)
		box.shadow_size = 0 if state == "focus" else 4
		box.shadow_offset = Vector2(0, 3)
		box.shadow_color = Color(0, 0, 0, 0.46)
		button.add_theme_stylebox_override(state, box)