extends "res://scripts/screen_base.gd"

signal close_requested

const Tasks = preload("res://scripts/daily_tasks.gd")
const FRAME = preload("res://assets/activities/crystal_frame.png")
const HERO = preload("res://assets/activities/daily_skyline.png")
const OBJECTS = preload("res://assets/activities/daily_objects.png")
const JEWELS = preload("res://assets/activities/daily_jewels.png")
const AMBER := Rect2(44,531,998,255)
const PEARL := Rect2(44,840,1000,245)
const ROSE := Rect2(42,1142,1003,256)
const BROWN := Color("32152f")
const GOLD_INK := Color("fff1f1")
const TOP := 378.0
const ROW_HEIGHT := 78.0

var wallet: Node
var cycle := ""
var task_rows: Array[Control] = []
var task_buttons: Array[Button] = []
var milestones: Array[Button] = []
var bars: Array[ColorRect] = []
var counts: Array[Label] = []
var points_label: Label
var cash_amount: Label
var feedback_label: Label
var feedback_tween: Tween
var footer_rule: Label
var claim_all_button: Button
var activity_bar: ColorRect
var milestone_nodes: Array[Label] = []

func _ready() -> void:
	stage = self
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var shade := ColorRect.new()
	shade.color = Color(0.086, 0.051, 0.082, 0.58)
	place(shade, "TaskShade", Rect2(0, 0, 1, 1))
	var frame := art(FRAME, "CrystalWindow", Rect2(174, 43, 1316, 852))
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/activities/crystal_window.gdshader")
	frame.material = material
	art(cut(HERO, Rect2(0,90,2172,524)), "TwilightChest", Rect2(197,-4,1110,226))
	var close := small_button("", region(Rect2(1397,72,76,74)), func(): Motion.dismiss(self, close_requested.emit))
	close.name = "CloseDailyTasks"
	close.accessibility_name = "关闭每日任务"
	skin(close, Rect2(733,118,299,293))
	var ring := close.get_theme_stylebox("focus") as StyleBoxFlat
	ring.set_corner_radius_all(34)
	ring.set_content_margin_all(0)
	ring.set_expand_margin_all(-4)
	for i in Tasks.TASKS.size():
		build_task(i)
	build_milestones()
	build_cash_display()
	var controls: Array[Button] = [close, claim_all_button]
	controls.append_array(task_buttons)
	controls.append_array(milestones)
	for i in controls.size():
		var button := controls[i]
		button.focus_next = button.get_path_to(controls[(i + 1) % controls.size()])
		button.focus_previous = button.get_path_to(controls[posmod(i - 1, controls.size())])
	wallet.changed.connect(refresh)
	var clock := Timer.new()
	clock.wait_time = 1.0
	add_child(clock)
	clock.timeout.connect(func():
		if Tasks.cycle_key(Time.get_unix_time_from_system()) != cycle:
			refresh()
	)
	clock.start()
	refresh()
	close.grab_focus.call_deferred()

func build_cash_display() -> void:
	var pearl := cut(preload("res://assets/activities/daily_cash_pearl.png"), Rect2(0, 130, 2098, 490))
	var capsule := art(pearl, "CashCapsule", Rect2(1185, 82, 203, 56))
	var bundle := TextureRect.new()
	bundle.texture = cut(OBJECTS, Rect2(73, 540, 250, 223))
	bundle.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bundle.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(bundle, "WalletCurrency", Rect2(0.055, 0.065, 0.29, 0.87), capsule)
	cash_amount = Label.new()
	cash_amount.add_theme_font_override("font", Typography.REGULAR)
	cash_amount.add_theme_color_override("font_color", Color("451432"))
	cash_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cash_amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cash_amount.clip_text = true
	cash_amount.add_theme_font_size_override("font_size", 32)
	place(cash_amount, "DailyCashAmount", Rect2(0.35, 0.025, 0.555, 0.91), capsule)
	cash_amount.resized.connect(fit_cash_amount)
	capsule.mouse_filter = Control.MOUSE_FILTER_PASS

func update_cash_display() -> void:
	var full := preload("res://scripts/amount_format.gd").number(wallet.cash_balance)
	cash_amount.text = full
	cash_amount.get_parent().tooltip_text = "现金  " + full
	fit_cash_amount()

func fit_cash_amount() -> void:
	if cash_amount.size.x < 1:
		return
	Typography.fit_line(cash_amount, 32, 13)
	weight(cash_amount, 2 if cash_amount.get_theme_font_size("font_size") >= 25 else 0)

func region(px: Rect2) -> Rect2:
	return Rect2(px.position / BASE, px.size / BASE)

func plate(node_name: String, rect: Rect2, fill: Color, edge: Color, radius: int) -> Panel:
	var node := Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(2)
	box.set_corner_radius_all(radius)
	node.add_theme_stylebox_override("panel", box)
	place(node, node_name, region(rect))
	return node

func aligned(value: String, rect: Rect2, pixels: int, ink: Color) -> Label:
	var node := label(value, region(rect), pixels, ink)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	return node

func fill_bar(node_name: String, rect: Rect2, color: Color) -> ColorRect:
	var fill := ColorRect.new()
	fill.color = color
	place(fill, node_name, region(rect))
	return fill

func art(texture: Texture2D, node_name: String, bounds: Rect2) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(node, node_name, region(bounds))
	return node

func cut(source: Texture2D, bounds: Rect2) -> AtlasTexture:
	var result := AtlasTexture.new()
	result.atlas = source
	result.region = bounds
	result.filter_clip = true
	return result

func skin(button: Button, active: Rect2 = AMBER, inactive: Rect2 = PEARL) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box := StyleBoxTexture.new()
		box.texture = cut(JEWELS, inactive if state == "disabled" else active)
		box.set_content_margin_all(0)
		box.modulate_color = Color(1.10,1.08,1.04) if state == "hover" else (Color("e3cfbc") if state == "pressed" else Color.WHITE)
		button.add_theme_stylebox_override(state, box)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(24)
	focus.set_border_width_all(1)
	focus.border_color = Color("ffdaba99")
	button.add_theme_stylebox_override("focus", focus)
	var tier := inactive == ROSE
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, BROWN if tier else Color("fffaf2"))
	button.add_theme_color_override("font_disabled_color", BROWN if tier else Color("634e60"))
	button.add_theme_color_override("font_outline_color", Color("9c440b"))

func prop(index: int, cash: bool, bounds: Rect2) -> void:
	var icons := [Rect2(28,76,343,301), Rect2(377,123,333,248), Rect2(719,90,329,294), Rect2(1080,82,308,318), Rect2(1394,112,363,261)]
	var bundles := [Rect2(73,540,250,223), Rect2(388,532,294,245), Rect2(707,532,317,245), Rect2(1050,513,335,265), Rect2(1390,499,376,289)]
	var texture := cut(OBJECTS, bundles[index] if cash else icons[index])
	art(texture, ("TierCash" if cash else "TaskProp") + str(index), bounds).stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

func weight(node: Label, edge: int = 1) -> void:
	node.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	node.add_theme_constant_override("outline_size", edge)
	node.add_theme_color_override("font_outline_color", node.get_theme_color("font_color"))

func build_task(index: int) -> void:
	var row := Control.new()
	place(row, "TaskRow%d" % index, Rect2(0, 0, 1, 1))
	task_rows.append(row)
	var first_child := get_child_count()
	var data: Array = Tasks.TASKS[index]
	var y := TOP + index * ROW_HEIGHT
	if index > 0:
		fill_bar("TaskRule%d" % index, Rect2(260, y, 1150, 1), Color("c7809a75"))
	prop(index, false, Rect2(294, y + 1, 117, 76))
	var task_name := aligned(data[1], Rect2(438, y + 8, 238, 62), 35, BROWN)
	weight(task_name, 2)
	task_name.tooltip_text = "%s · +%d 活跃度" % [data[2], data[6]]
	task_name.mouse_filter = MOUSE_FILTER_PASS
	plate("TaskTrack%d" % index, Rect2(688, y + 21, 222, 37), Color("f5d8e6"), Color("c176a3"), 19)
	bars.append(progress_fill("TaskFill%d" % index, Rect2(690, y + 23, 0, 33)))
	counts.append(label("", region(Rect2(688, y + 18, 222, 42)), 25, BROWN))
	prop(0, true, Rect2(957, y + 12, 76, 56))
	weight(aligned("+%d元" % data[5], Rect2(1040, y + 10, 145, 58), 32, BROWN), 2)
	var button := small_button("", region(Rect2(1201, y + 8, 202, 62)), claim.bind(index, false))
	button.name = "TaskClaim%d" % index
	button.accessibility_description = task_name.tooltip_text
	# Keep the explanation on the task name so it never covers the claim target.
	skin(button)
	task_buttons.append(button)
	var contents := get_children().slice(first_child)
	for node in contents:
		node.reparent(row, false)

func build_milestones() -> void:
	art(cut(JEWELS, Rect2(58,40,654,430)), "ActivityPoints", Rect2(254,204,227,148))
	weight(label("活跃度", region(Rect2(274,228,184,35)), 27, BROWN))
	points_label = label("", region(Rect2(274,257,184,75)), 61, BROWN)
	weight(points_label, 2)
	plate("MilestoneTrack", Rect2(486, 233, 826, 10), Color("743459"), Color("dfa7c3"), 5)
	activity_bar = progress_fill("MilestoneFill", Rect2(491, 235, 0, 6), true)
	for i in Tasks.MILESTONES.size():
		var center := milestone_x(i)
		var row: Array = Tasks.MILESTONES[i]
		var button := small_button("", region(Rect2(center - 74, 309, 148, 43)), claim.bind(i, true))
		button.name = "MilestoneClaim%d" % i
		skin(button, AMBER, ROSE)
		button.add_theme_font_size_override("font_size", 24)
		milestones.append(button)
		prop(i, true, Rect2(center - 64, 264 - i * 3, 128, 53 + i * 3))
		var jewel := art(preload("res://assets/activities/crystal_v2_gem.png"), "TierJewel%d" % i, Rect2(center - 17, 221, 34, 34))
		var gem := label("", region(Rect2(center - 24, 218, 48, 37)), 23, GOLD_INK)
		gem.add_theme_font_override("font", ThemeDB.fallback_font)
		var receipt := art(preload("res://assets/activities/crystal_v2_gem.png"), "Receipt%d" % i, Rect2(center + 24,330,34,34))
		receipt.modulate = Color("c269b6")
		var stamp := label("✓", region(Rect2(center + 24,329,34,34)), 22, Color.WHITE)
		stamp.add_theme_font_override("font", ThemeDB.fallback_font)
		gem.set_meta("receipt", receipt)
		gem.set_meta("stamp", stamp)
		gem.set_meta("jewel", jewel)
		milestone_nodes.append(gem)
		label(str(row[0]), region(Rect2(center - 64, 177, 128, 40)), 27, GOLD_INK)
	footer_rule = label("", region(Rect2(300,795,337,58)), 24, BROWN)
	weight(footer_rule)
	feedback_label = label("", region(Rect2(1040, 796, 336, 55)), 19, BROWN)
	footer_rule.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	feedback_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	claim_all_button = small_button("一键领取", region(Rect2(656, 781, 366, 86)), claim_all)
	claim_all_button.name = "ClaimAllDailyRewards"
	claim_all_button.add_theme_font_size_override("font_size", 39)
	skin(claim_all_button)

func milestone_x(index: int) -> float:
	return 586.0 + 180.0 * index

func refresh() -> void:
	cycle = Tasks.cycle_key(Time.get_unix_time_from_system())
	var record: Dictionary = wallet.activity_progress.get(cycle, {})
	var points := Tasks.points(record)
	points_label.text = str(points)
	var order: Array[int] = []
	var receipts: Dictionary = record.get("claimed", {})
	for claimed in [false, true]:
		for i in Tasks.TASKS.size():
			if receipts.has(Tasks.reward(i, false, record).id) == claimed:
				order.append(i)
	for slot in order.size():
		var index := order[slot]
		var row := task_rows[index]
		var offset := (slot - index) * ROW_HEIGHT
		row.offset_top = offset
		row.offset_bottom = offset
	animate_fill(activity_bar, milestone_position(points))
	footer_rule.text = "每日 00:00 刷新"
	footer_rule.tooltip_text = "北京时间"
	footer_rule.mouse_filter = MOUSE_FILTER_PASS
	update_cash_display()
	var available: int = wallet.daily_reward_count()
	claim_all_button.disabled = available == 0 or not wallet.persistence
	claim_all_button.add_theme_constant_override("outline_size", 0 if claim_all_button.disabled else 3)
	for i in Tasks.TASKS.size():
		var task: Array = Tasks.TASKS[i]
		var current := mini(int(record.get("counts", {}).get(task[3], 0)), int(task[4]))
		counts[i].text = "%d/%d" % [current, task[4]]
		counts[i].add_theme_color_override("font_color", Color.WHITE if current >= int(task[4]) else BROWN)
		weight(counts[i])
		animate_fill(bars[i], 690.0 + 218.0 * float(current) / int(task[4]))
		update_claim(task_buttons[i], Tasks.reward(i, false, record), record, false)
	for i in Tasks.MILESTONES.size():
		var reward := Tasks.reward(i, true, record)
		update_claim(milestones[i], reward, record, true)
		var gem := milestone_nodes[i]
		var claimed: bool = receipts.has(reward.id)
		gem.get_meta("receipt").visible = claimed
		gem.get_meta("stamp").visible = claimed
		gem.text = "✓" if claimed else ""
		var jewel: TextureRect = gem.get_meta("jewel")
		jewel.texture = preload("res://assets/activities/crystal_v2_gold_gem.png") if reward.reached and not claimed else preload("res://assets/activities/crystal_v2_gem.png")
		jewel.modulate = Color("d887c9") if claimed else Color.WHITE
		gem.add_theme_color_override("font_color", Color("fff1f1") if claimed else (Color("ffd468") if reward.reached else Color("e0b9d4")))

func progress_fill(node_name: String, rect: Rect2, hero: bool = false) -> ColorRect:
	var fill := fill_bar(node_name, rect, Color.WHITE)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/activities/crystal_progress.gdshader")
	material.set_shader_parameter("hero", hero)
	fill.material = material
	return fill

func animate_fill(fill: ColorRect, end_x: float) -> void:
	var target := end_x / BASE.x
	if is_equal_approx(float(fill.get_meta("progress_target", -1.0)), target):
		return
	fill.set_meta("progress_target", target)
	if fill.has_meta("progress_tween"):
		var previous: Tween = fill.get_meta("progress_tween")
		if previous.is_valid():
			previous.kill()
	var transition := fill.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if target > fill.anchor_right:
		var finish := fill.material as ShaderMaterial
		finish.set_shader_parameter("sweep", -0.25)
		transition.tween_property(finish, "shader_parameter/sweep", 1.28, 0.72)
	transition.tween_property(fill, "anchor_right", target, 0.48)
	fill.set_meta("progress_tween", transition)

func milestone_position(points: int) -> float:
	var previous_threshold := 0
	var previous_x := 491.0
	for i in Tasks.MILESTONES.size():
		var threshold: int = Tasks.MILESTONES[i][0]
		var x := milestone_x(i)
		if points <= threshold:
			return lerpf(previous_x, x, float(points - previous_threshold) / float(threshold - previous_threshold))
		previous_threshold = threshold
		previous_x = x
	return previous_x

func update_claim(button: Button, reward: Dictionary, record: Dictionary, milestone: bool) -> void:
	var claimed: bool = record.get("claimed", {}).has(reward.id)
	var state := "已领取" if claimed else ("领取" if reward.reached else ("未达成" if milestone else "未完成"))
	button.text = ("+%d元" % reward.amount if milestone else ("✓ 已领取" if claimed else state))
	button.disabled = claimed or not reward.reached
	button.add_theme_constant_override("outline_size", 0 if button.disabled or milestone else 3)
	if milestone:
		button.tooltip_text = state
	else:
		button.add_theme_font_size_override("font_size", 27 if button.disabled else 33)

func claim(index: int, milestone: bool) -> void:
	var error: String = wallet.claim_daily_task(index, milestone, cycle)
	show_claim_feedback("已领取现金" if error.is_empty() else error)

func claim_all() -> void:
	var result: Dictionary = wallet.claim_all_daily_tasks(cycle)
	show_claim_feedback("已领取 %d 项 · +%d 现金" % [result.count, result.amount] if result.error.is_empty() else result.error)

func show_claim_feedback(message: String) -> void:
	feedback_label.text = message

	if feedback_tween and feedback_tween.is_valid():
		feedback_tween.kill()
	feedback_label.modulate.a = 1.0
	feedback_tween = create_tween()
	feedback_tween.tween_interval(1.45)
	feedback_tween.tween_property(feedback_label, "modulate:a", 0.0, 0.35)
