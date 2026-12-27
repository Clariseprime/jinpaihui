extends "res://scripts/screen_base.gd"

signal close_requested
signal station_requested(game: String, activity: int)

const Progress = preload("res://scripts/activity_progress.gd")
const Badge = preload("res://scripts/reward_badge.gd")
const MARKERS := [
	["21点", "猜大小", "老虎机", "斗地主"],
	["已结算手数", "起手 21 点"],
	["小", "和", "大"],
	["已结算转数", "获得派彩", "三同图案"],
	["地主", "农民"]
]

const TITLES := ["四桌巡游", "黑桃金凤之夜", "十四点开盅", "金铃回响", "紫幕两面"]
const DESCRIPTIONS := [
	"四种玩法各完成一局，输赢均计入。",
	"完成 21 点对局，另有起手 21 点挑战。",
	"分别以小、和、大完成有效下注并结算。",
	"完成转动与派彩目标，三同图案为额外挑战。",
	"体验地主和农民两种身份，完成对应对局。"
]

var selected := 0
var backdrop_tween: Tween
var wallet: Node
var artwork: TextureRect
var title: Label
var patrol_heading: TextureRect
var status: Label
var description: Label
var totals: Label
var feedback_label: Label
var feedback_timer: Timer
var progress_content: Control
var tabs: Array[Button] = []
var shown_phase := ""
var shown_cycle := ""
var daily_button: Button

const FITTINGS := preload("res://assets/activities/gala_fittings.png")
const STATIONS := preload("res://assets/activities/gala_stations.png")
const SERIF := preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
const STATION_CROPS := [Rect2(30, 30, 716, 450), Rect2(831, 26, 630, 449), Rect2(80, 506, 610, 502), Rect2(787, 530, 731, 480)]
const PLAQUE := Rect2(609, 684, 704, 133)
const TRAY := Rect2(0, 0, 1922, 380)

func tile(source: Texture2D, crop: Rect2) -> AtlasTexture:
	var result := AtlasTexture.new()
	result.atlas = source
	result.region = crop
	result.filter_clip = true
	return result

func station_lights(counts: Dictionary) -> void:
	var lights := Node2D.new()
	progress_content.add_child(lights)
	lights.draw.connect(func():
		var scale_xy := size / Vector2(1280, 720)
		var ends := [Vector2(441, 566), Vector2(659, 791), Vector2(902, 1042)]
		for j in 3:
			var lit := int(counts.get(Progress.OBJECTIVES[0][j], 0)) > 0
			var path := PackedVector2Array()
			for k in 33:
				var t := k / 32.0
				var bend := 4.0 * t * (1.0 - t)
				path.append(Vector2(lerpf(ends[j].x, ends[j].y, t), 404 + bend * (39 if j != 1 else -38)) * scale_xy)
			lights.draw_polyline(path, Color("9b4c24bb"), 4.0, true)
			lights.draw_polyline(path, Color("ffcc79"), 2.0, true)
			for k in range(0, 33, 2):
				var pos := path[k]
				lights.draw_circle(pos, 10 if lit else 7, Color("ffd04c45"), true, -1, true)
				lights.draw_circle(pos, 5, Color("ffb333aa"), true, -1, true)
				lights.draw_circle(pos, 3 if lit else 2.3, Color("fffbdc"), true, -1, true)
	)

const DIRECTORY_ICONS := preload("res://assets/activities/gala_sideicons.png")
const DIRECTORY_SKINS := preload("res://assets/activities/gala_sidetabs.png")

func directory_skin(button: Button, daily: bool) -> void:
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.add_theme_font_override("font", SERIF)
	button.add_theme_font_size_override("font_size", 25 if daily or button.text.length() > 5 else 28)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var active: bool = state in ["pressed", "hover_pressed"]
		var box := StyleBoxTexture.new()
		var crop := Rect2(20, 977, 1213, 181) if daily else (Rect2(20, 105, 1213, 424) if active else Rect2(20, 534, 1213, 406))
		box.texture = tile(DIRECTORY_SKINS, crop)
		box.set_content_margin_all(0)
		if daily:
			box.set_expand_margin(SIDE_TOP, 4)
			box.set_expand_margin(SIDE_BOTTOM, 5)
			box.content_margin_bottom = 4
		else:
			box.content_margin_left = 101
			box.content_margin_right = 7
			box.set_expand_margin_all(5)
		box.modulate_color = Color(1.13,1.08,1.04) if "hover" in state else (Color.WHITE if active else Color(1,1,1,0.72))
		button.add_theme_stylebox_override(state, box)
		var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		button.add_theme_color_override(key, Color("fff0c6") if active or "hover" in state else Color("ffe2c9"))
	button.add_theme_color_override("font_focus_color", Color("fff1c2"))
	button.add_theme_color_override("font_outline_color", Color("3f132890"))
	button.add_theme_constant_override("outline_size", 3)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("ffeab499")
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(23)
	button.add_theme_stylebox_override("focus", focus)

func _ready() -> void:
	stage = self
	artwork = TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	place(artwork, "ActivityArtwork", Rect2(0, 0, 1, 1))

	var rail := image_layer(preload("res://assets/activities/gala_sideart.png"), "DirectoryGlass", Rect2(0, 0, 0.177, 1), self)
	rail.modulate.a = 0.96
	var back := small_button("", Rect2(0.006, 0.012, 0.046, 0.075), func(): Motion.dismiss(self, close_requested.emit))
	back.name = "CloseActivities"
	back.accessibility_name = "返回"
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		back.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var arrow := image_layer(tile(DIRECTORY_ICONS, Rect2(1128, 551, 307, 431)), "BackArrow", Rect2(.32,.19,.36,.62), back)
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back.mouse_entered.connect(func(): arrow.modulate = Color(1.22,1.15,1.08))
	back.mouse_exited.connect(func(): arrow.modulate = Color.WHITE)
	var heading := label("活动中心", Rect2(0.054, 0.012, 0.115, 0.074), 39, Color("ffe5ae"))
	heading.add_theme_font_override("font", SERIF)
	var divider := ColorRect.new()
	divider.color = Color("ffd796aa")
	place(divider, "HeaderSeparator", Rect2(.046,.027,.0009,.045))
	var rule := preload("res://assets/shop/rework_rule.svg")
	var left := image_layer(rule, "HeadRuleLeft", Rect2(.013,.082,.087,.015), self)
	left.flip_h = true
	image_layer(rule, "HeadRuleRight", Rect2(.077,.082,.087,.015), self)
	daily_button = small_button("▾  日常", Rect2(0.014, 0.128, 0.154, 0.046), toggle_daily)
	daily_button.name = "DailyCategory"
	directory_skin(daily_button, true)
	var crops := [Rect2(29,47,475,410), Rect2(514,0,505,509), Rect2(1093,35,396,452), Rect2(35,520,465,475), Rect2(522,527,496,478)]
	for i in TITLES.size():
		var button := small_button(TITLES[i], Rect2(0.0095, 0.196 + 0.112 * i, 0.163, 0.09), select_activity.bind(i))
		button.toggle_mode = true
		button.name = "Activity%d" % (i + 1)
		directory_skin(button, false)
		var icon := image_layer(tile(DIRECTORY_ICONS, crops[i]), "ActivityIcon", Rect2(.002,-.055,.405,1.11), button)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.pivot_offset = Vector2(55, 46)
		tabs.append(button)

	title = label("", Rect2(0.282, 0.058, 0.514, 0.127), 74, Color("fff2ce"))
	title.add_theme_color_override("font_outline_color", Color("59283d"))
	title.add_theme_constant_override("outline_size", 4)
	patrol_heading = image_layer(preload("res://assets/activities/tour_title.png"), "PatrolHeading", Rect2(0.397, 0.040, 0.35, 0.16), self)
	patrol_heading.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	status = label("", Rect2(0.435, 0.285, 0.207, 0.030), 17, Color("fff0d8"))
	status.hide()
	description = label("", Rect2(0.30, 0.205, 0.565, 0.045), 27, Color("fff2dc"))
	feedback_label = label("", Rect2(0.35, 0.963, 0.46, 0.036), 20, Color("fff5df"))
	totals = label("", Rect2(0.31, 0.252, 0.546, 0.035), 22, Color("fff1db"))
	wallet.changed.connect(refresh_progress)
	var clock := Timer.new()
	clock.wait_time = 1.0
	add_child(clock)
	clock.timeout.connect(func():
		var now := Time.get_unix_time_from_system()
		var cycle: Dictionary = wallet.activity_cycles_at(now).get(selected, {})
		if String(cycle.get("id", "")) != shown_cycle or Progress.phase(cycle, now) != shown_phase:
			refresh_progress()
		else:
			refresh_reward_badges()
	)
	clock.start()
	reward_wallet(wallet, "chips", Rect2(0.740, 0.016, 0.119, 0.047))
	reward_wallet(wallet, "cash", Rect2(0.870, 0.016, 0.116, 0.047))
	for capsule in [get_node("ChipCapsule"), get_node("CashCapsule")]:
		var skin := capsule.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		skin.bg_color = Color("39192edc")
		skin.border_color = Color("ecc99a")
		skin.set_corner_radius_all(23)
		capsule.add_theme_stylebox_override("panel", skin)
	select_activity(0)

func decoration(asset: String, node_name: String, area: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = load("res://assets/activities/" + asset + ".svg")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(art, node_name, area)
	return art

func skin_button(button: Button, idle: String, selected_skin: String, pixels: int) -> void:
	button.add_theme_font_size_override("font_size", pixels)
	button.add_theme_color_override("font_color", Color("f4d9ac"))
	button.add_theme_color_override("font_pressed_color", Color("ffe6b2"))
	button.add_theme_color_override("font_hover_color", Color("fff1c9"))
	button.add_theme_color_override("font_focus_color", Color("ffe6b2"))
	button.add_theme_color_override("font_hover_pressed_color", Color("fff1c9"))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var skin := StyleBoxTexture.new()
		var asset := selected_skin if state in ["pressed", "hover_pressed"] else idle
		skin.texture = tile(FITTINGS, Rect2(329, 374, 1260, 160) if asset in ["active", "center_selected"] else Rect2(332, 540, 1254, 137))
		skin.modulate_color = Color(1.13, 1.08, 1.03) if "hover" in state else Color.WHITE
		if state == "pressed" and idle == selected_skin:
			skin.modulate_color = Color(0.89, 0.86, 0.82)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			skin.set_content_margin(side, 0)
		button.add_theme_stylebox_override(state, skin)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.border_color = Color("ffe1a0")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(13)
	button.add_theme_stylebox_override("focus", focus)

func toggle_daily() -> void:
	var expanded := not tabs[0].visible
	for tab in tabs:
		tab.visible = expanded
	daily_button.text = "▾  日常" if expanded else "▸  日常"

func select_activity(index: int) -> void:
	selected = index
	feedback_label.text = ""
	var next: Texture2D = preload("res://assets/activities/gala_salon.png") if selected == 0 else load("res://assets/activities/tour_scene%d.png" % selected)
	for line in [description, totals]:
		line.add_theme_color_override("font_color", Color("51152a") if selected == 0 else Color("fff3db"))
		line.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if selected == 0 else Color("311425"))
		line.add_theme_constant_override("outline_size", 0 if selected == 0 else 4)
		line.add_theme_color_override("font_outline_color", Color("31142599"))
	if artwork.texture != next:
		if backdrop_tween and backdrop_tween.is_valid():
			backdrop_tween.kill()
		artwork.texture = next
		artwork.modulate.a = 0.76
		backdrop_tween = artwork.create_tween()
		backdrop_tween.tween_property(artwork, "modulate:a", 1.0, 0.26)
	title.text = TITLES[selected]
	title.visible = selected != 0
	patrol_heading.visible = selected == 0
	description.text = DESCRIPTIONS[selected]
	for i in tabs.size():
		tabs[i].set_pressed_no_signal(i == selected)
		var symbol := tabs[i].get_node("ActivityIcon") as TextureRect
		symbol.pivot_offset = symbol.size * .5
		Motion.tween(symbol,"tab_icon").tween_property(symbol, "scale", Vector2.ONE * (1.09 if i == selected else .95), .13)
	refresh_progress()

func under(parent: Control, text_value: String, area: Rect2, pixels: int, color: Color) -> Label:
	var node := label(text_value, area, pixels, color)
	node.reparent(parent, false)
	return node

func progress_art(asset: String, node_name: String, area: Rect2) -> void:
	decoration(asset, node_name, area).reparent(progress_content, false)

func refresh_reward_badges() -> void:
	var available_rewards: Array[int] = wallet.activity_reward_counts()
	var total_available := 0
	for index in tabs.size():
		Badge.show_count(tabs[index], available_rewards[index])
		total_available += available_rewards[index]
	Badge.show_count(daily_button, total_available)

func refresh_progress() -> void:
	refresh_reward_badges()
	if is_instance_valid(progress_content):
		remove_child(progress_content)
		progress_content.queue_free()
	progress_content = Control.new()
	place(progress_content, "ProgressAndRewards", Rect2(0, 0, 1, 1))
	var now := Time.get_unix_time_from_system()
	var cycle: Dictionary = wallet.activity_cycles_at(now).get(selected, {})
	shown_cycle = cycle.get("id", "")
	var record: Dictionary = wallet.activity_progress.get(cycle.get("id", ""), {})
	var counts: Dictionary = record.get("counts", {})
	var rewards: Dictionary = cycle.get("rewards", {})
	shown_phase = Progress.phase(cycle, now)
	status.text = {"pending": "未开始 · 待排期" if cycle.is_empty() else "未开始", "active": "进行中", "ended": "已结束"}[shown_phase]
	var keys: Array = Progress.OBJECTIVES[selected]
	if selected == 0:
		station_lights(counts)
		var bounds := [Rect2(240, 281, 263, 174), Rect2(517, 281, 207, 162), Rect2(742, 231, 234, 212), Rect2(978, 277, 262, 178)]
		for i in keys.size():
			var objective: String = keys[i]
			var area: Rect2 = bounds[i]
			build_station(objective.trim_prefix("play:"), i, MARKERS[selected][i], Rect2(area.position / Vector2(1280,720), area.size / Vector2(1280,720)), area.get_center().x / 1280.0, 0.598 if i in [0,3] else 0.581, int(counts.get(objective, 0)) > 0)
	else:
		var game: String = ["", "blackjack", "dice", "slots", "doudizhu"][selected]
		build_station(game, selected + 3, ["", "21点", "猜大小", "老虎机", "斗地主"][selected], Rect2(0.365, 0.313, 0.342, 0.319), 0.536, 0.615, false)
		for i in keys.size():
			var value := int(counts.get(keys[i], 0))
			var side := 0.242 if i % 2 == 0 else 0.748
			var top := 0.399 + (i / 2) * 0.106
			var marker := small_button("%s  ·  %d" % [MARKERS[selected][i], value], Rect2(side, top, 0.173, 0.048), func(): {}, progress_content)
			skin_button(marker, "glass", "active", 23)
			marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
			marker.focus_mode = Control.FOCUS_NONE
	var summary := ""
	if selected in [0, 2, 4]:
		summary = "完成 %d/%d" % [Progress.distinct(selected, counts), keys.size()]
	if Progress.STAGES[selected].any(func(row): return int(rewards.get(row[0], 0)) <= 0):
		summary = "建议奖励 · 待确认" if summary.is_empty() else summary + "  ·  建议奖励待确认"
	if shown_cycle.begins_with("daily:"):
		summary = "每日 00:00 刷新" if summary.is_empty() else summary + "  ·  每日 00:00 刷新"
	totals.text = summary if shown_phase == "active" else status.text + "  ·  " + summary

	var rows: Array = Progress.STAGES[selected]
	var receipts: Dictionary = record.get("claimed", {})
	var tray := image_layer(tile(FITTINGS, TRAY), "RewardTable", Rect2(0.196, 0.68, 0.764, 0.298), progress_content)
	tray.modulate = [Color("fff8f3"), Color("f6dfc4"), Color("f4d5c5"), Color("f6dfc4"), Color("e2cded")][selected]
	var order: Array[Dictionary] = []
	for claimed in [false, true]:
		for i in rows.size():
			if receipts.has(rows[i][0]) == claimed:
				order.append({"index": i, "row": rows[i]})
	var spacing := 0.654 / float(order.size())
	for slot in order.size():
		var i: int = order[slot].index
		var row: Array = order[slot].row
		var x := 0.252 + float(slot) * spacing
		var progress := Progress.progress(selected, row, counts)
		var reached := progress >= int(row[3])
		var approved := int(rewards.get(row[0], 0))
		var claimed := receipts.has(row[0])
		var available := shown_phase == "active" and reached and not claimed and approved > 0
		var caption := "未开始"
		if claimed:
			caption = "已领取"
		elif shown_phase == "ended":
			caption = "已过期"
		elif shown_phase == "active":
			caption = "领取" if available else ("待确认" if reached else "未达成")
		var cash := selected == 4
		var stack: int = [1, 2, 4, 0, 1][i] if selected == 0 else clampi(ceili(float(row[4]) / 43.0) - 1, 0, 4)
		if cash:
			currency_icon("cash", "RewardCurrency%d" % i, Rect2(x + spacing * 0.29, 0.723, spacing * 0.42, 0.061), progress_content)
		else:
			var sheet := preload("res://assets/activities/tour_chips.png")
			var tile := AtlasTexture.new()
			tile.atlas = sheet
			var crops := [Rect2(0, 222, 380, 341), Rect2(383, 206, 405, 371), Rect2(793, 196, 410, 391), Rect2(1205, 127, 452, 470), Rect2(1660, 91, 512, 517)]
			tile.region = crops[stack]
			tile.filter_clip = true
			var height := 0.066 + stack * 0.004
			var pile := image_layer(tile, "RewardPile%d" % i, Rect2(x + spacing * 0.19, 0.786 - height, spacing * 0.62, height), progress_content)
			pile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var condition := under(progress_content, row[1], Rect2(x, 0.791, spacing, 0.035), 20, Color("512631"))
		condition.name = "RewardRow%d" % i
		condition.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		var amount := under(progress_content, "%d %s" % [approved if approved > 0 else row[4], "现金" if cash else "筹码"], Rect2(x, 0.827, spacing, 0.043), 30, Color("602638"))
		amount.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		var claim := small_button(caption, Rect2(x + spacing * 0.13, 0.876, spacing * 0.74, 0.042), claim_stage.bind(selected, str(row[0])), progress_content)
		claim.name = "ClaimStage%d" % i
		skin_button(claim, "glass", "active", 19)
		var disabled := StyleBoxTexture.new()
		disabled.texture = region_button(claimed)
		disabled.set_content_margin_all(0)
		claim.add_theme_stylebox_override("disabled", disabled)
		claim.add_theme_color_override("font_disabled_color", Color("583641"))
		if caption == "未达成": claim.text = "%s  %d/%d" % [caption, progress, int(row[3])]
		if available:
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				var gold := StyleBoxTexture.new()
				gold.texture = tile(preload("res://assets/shop/river_plate.png"), Rect2(72,744,1110,261))
				gold.modulate_color = Color(1.12, 1.09, 1.0) if "hover" in state else Color.WHITE
				gold.set_content_margin_all(0)
				claim.add_theme_stylebox_override(state, gold)
				claim.add_theme_color_override("font_" + state + "_color", Color("56252a"))
			claim.add_theme_color_override("font_color", Color("56252a"))
		claim.disabled = not available
		claim.tooltip_text = "%d/%d" % [mini(progress, int(row[3])), int(row[3])]
		if slot > 0:
			var line := ColorRect.new()
			line.color = Color("a66b6557")
			place(line, "RewardDivider%d" % slot, Rect2(x, 0.746, 0.001, 0.166), progress_content)

func image_layer(texture: Texture2D, id: String, rect: Rect2, parent: Control) -> TextureRect:
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture = texture
	place(picture, id, rect, parent)
	return picture

func build_station(game: String, prop: int, caption: String, area: Rect2, center: float, y: float, met: bool) -> void:
	var base_y := area.end.y - 0.021
	for layer in 2:
		var shade := GradientTexture2D.new()
		shade.fill = GradientTexture2D.FILL_RADIAL
		shade.fill_from = Vector2(0.5, 0.5)
		shade.fill_to = Vector2(1, 0.5)
		shade.gradient = Gradient.new()
		shade.gradient.colors = PackedColorArray([Color("391320af") if layer else Color("52163370"), Color("42122600")])
		var w := area.size.x * (0.99 if layer else 1.22)
		var h := 0.044 if layer else 0.087
		image_layer(shade, "Ground%d_%s" % [layer, game], Rect2(center-w/2, base_y-h/2, w,h), progress_content)
	var source: Texture2D = tile(STATIONS, STATION_CROPS[prop]) if prop < 4 else load("res://assets/activities/tour_prop%d.png" % prop)
	var artwork_piece := image_layer(source, "StationArt_" + game, area, progress_content)
	artwork_piece.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork_piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var hit := small_button("", Rect2(area.position, Vector2(area.size.x, y + 0.062 - area.position.y)), station_requested.emit.bind(game, selected), progress_content)
	hit.name = "Station_" + game
	hit.accessibility_name = caption
	hit.flat = true
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var plaque := image_layer(tile(FITTINGS, PLAQUE), "StationPlaque_" + game, Rect2(center - 0.054, y, 0.108, 0.055), progress_content)
	plaque.modulate = Color(1.28, 1.18, 1.05) if met else Color.WHITE
	var text_node := under(progress_content, caption, Rect2(center - 0.054, y, 0.108, 0.054), 25, Color("fff0c9"))
	text_node.add_theme_font_override("font", SERIF)
	if met:
		var check := under(progress_content, "✓", Rect2(center + 0.035, y - 0.009, 0.024, 0.044), 26, Color("fff7c2"))
		check.add_theme_font_override("font", ThemeDB.fallback_font)
		check.add_theme_constant_override("outline_size", 7)
		check.add_theme_color_override("font_outline_color", Color("743427"))
	hit.mouse_entered.connect(func(): artwork_piece.modulate = Color(1.12, 1.08, 1.03))
	hit.mouse_exited.connect(func(): artwork_piece.modulate = Color.WHITE)
	hit.button_down.connect(func(): artwork_piece.modulate = Color("ddc5b5"))
	hit.button_up.connect(func(): artwork_piece.modulate = Color.WHITE)

func region_button(claimed: bool) -> Texture2D:
	return preload("res://assets/activities/crystal_v2_claimed.png") if claimed else tile(preload("res://assets/shop/river_plate.png"), Rect2(75,1016,1105,238))

func claim_stage(activity: int, reward_id: String) -> void:
	if selected != activity:
		return
	var index: int = Progress.STAGES[activity].find_custom(func(row): return row[0] == reward_id)
	if index < 0:
		return
	var failure: String = wallet.claim_activity_stage(activity, index)
	feedback_label.text = failure if not failure.is_empty() else "奖励已领取"

	if not is_instance_valid(feedback_timer):
		feedback_timer = Timer.new()
		feedback_timer.one_shot = true
		add_child(feedback_timer)
		feedback_timer.timeout.connect(func(): feedback_label.text = "")
	feedback_timer.start(2.2)
