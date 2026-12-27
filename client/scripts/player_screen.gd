extends "res://scripts/screen_base.gd"

signal notice_requested(message: String)
signal return_requested
const Art = preload("res://scripts/club_atelier.gd")
const Profile = preload("res://scripts/player_profile.gd")
const Portrait = preload("res://scripts/avatar_portrait.gd")
var return_caption := "返回大厅"
var session: Node
var section := "overview"
var game := "blackjack"
var body: Control
var portrait: Portrait
var chips_label: Label
var title_label: Label
var tabs: Dictionary = {}
var scroll: ScrollContainer
const INK := Color("36261f")
const MUTED := Color("534131")
const ACCENT := Color("80571f")
const GREEN := Color("18684a")

func _ready() -> void:
	stage = Control.new()
	stage.name = "PlayerDetailsComposition"
	stage.size = BASE
	add_child(stage)
	mouse_filter = Control.MOUSE_FILTER_STOP
	surface(Rect2(0, 0, 1672, 941), Color(0.035, 0.033, 0.025, 0.70), 0)
	Art.art(stage, Art.LEATHER, Rect2(150, 84, 1372, 780))
	var page := Art.art(stage, Art.PAPER, Rect2(396, 91, 1119, 766))
	var ink_wash := Shader.new()
	ink_wash.code = "shader_type canvas_item; void fragment(){float weight = smoothstep(0.04,0.18,UV.y)*(1.0-smoothstep(0.72,0.94,UV.y));COLOR.rgb=mix(COLOR.rgb,vec3(0.99,0.93,0.82),0.62*weight);}"
	page.material = ShaderMaterial.new()
	page.material.shader = ink_wash
	Art.art(stage, 18, Rect2(222, 116, 106, 106))
	text_at("个人信息", Rect2(165, 226, 220, 54), 32, Color("ffe6ad")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close := control_button("×", Rect2(1460, 72, 62, 62), func(): Motion.dismiss(self, return_requested.emit), "ReturnFromPlayer")
	for state in ["normal", "hover", "pressed", "focus"]:
		var style: StyleBoxFlat = close.get_theme_stylebox(state)
		style.set_corner_radius_all(31)
	close.tooltip_text = return_caption
	close.add_theme_font_size_override("font_size", 34)
	var ids := ["overview", "stats", "achievements", "titles", "avatars"]
	var names := ["总览", "分玩法战绩", "成就", "称号", "预设头像"]
	for i in ids.size():
		var id: String = ids[i]
		tabs[id] = control_button(names[i], Rect2(172, 317 + i * 94, 204, 68), func(): select_section(id), "PlayerTab_" + id)
		tabs[id].set_meta("caption", names[i])
	body = Control.new()
	body.name = "PlayerPageBody"
	body.position = Vector2(435, 137)
	body.size = Vector2(1184, 768)
	body.scale = Vector2.ONE * 0.875
	stage.add_child(body)
	resized.connect(fit_safe_area)
	fit_safe_area()
	session.changed.connect(refresh)
	refresh()

func surface(rect: Rect2, color: Color, radius: int = 12, parent: Control = null) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	p.add_theme_stylebox_override("panel", style)
	(parent if parent != null else stage).add_child(p)
	return p

func text_at(value: String, rect: Rect2, pixels: int = 22, color: Color = INK, parent: Control = null) -> Label:
	var t := Label.new()
	t.text = value
	t.position = rect.position
	t.size = rect.size
	t.add_theme_font_override("font", font)
	t.add_theme_font_size_override("font_size", maxi(19, pixels))
	t.add_theme_color_override("font_color", color)
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else stage).add_child(t)
	return t

func control_button(caption: String, rect: Rect2, callback: Callable, id: String, parent: Control = null) -> Button:
	var b := Motion.control()
	b.name = id
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color("f7e5c3"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("c9bca2"))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("35554a") if state in ["hover", "focus"] else Color("284039")
		if state == "disabled": style.bg_color = Color("1b2b27")
		style.set_corner_radius_all(7)
		style.corner_detail = 16
		style.border_color = Color("a88a54")
		style.set_border_width_all(1)
		if state == "focus":
			style.border_color = ACCENT
			style.set_border_width_all(2)
		b.add_theme_stylebox_override(state, style)
	(parent if parent != null else stage).add_child(b)
	if id != "ReturnFromPlayer": Art.skin(b, Art.LEATHER)
	b.pressed.connect(callback)
	return b

func select_section(id: String) -> void:
	var changed := section != id
	section = id
	scroll = null
	refresh()
	if changed: Motion.arrive(body, Vector2(9, 0))

func refresh() -> void:
	for id in tabs:
		var active: bool = id == section
		var tab: Button = tabs[id]
		tab.text = str(tab.get_meta("caption"))
		Art.skin(tab, Art.BRASS if active else Art.LEATHER, not active)
	var old_scroll := scroll.scroll_vertical if is_instance_valid(scroll) else 0
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	scroll = null
	match section:
		"overview": build_overview()
		"stats": build_stats()
		"achievements": build_achievements()
		"titles": build_titles()
		"avatars": build_avatars()
	if is_instance_valid(scroll) and old_scroll > 0:
		scroll.set_deferred("scroll_vertical", old_scroll)

static func number(value: int) -> String:
	return preload("res://scripts/amount_format.gd").number(value)

static func signed(value: int) -> String:
	return ("+" if value > 0 else "") + number(value)

static func stamp(value: float) -> String:
	return Time.get_datetime_string_from_unix_time(int(value + Time.get_time_zone_from_system().bias * 60)).replace("T", " ")

func heading(value: String, detail: String) -> void:
	text_at(value, Rect2(0, 0, 1160, 44), 30, INK, body)
	text_at(detail, Rect2(0, 49, 1160, 28), 17, MUTED, body)

func metric_cell(caption: String, value: String, x: float, y: float, width: float = 280) -> void:
	var figure := text_at(value, Rect2(x, y, width, 50), 33, ACCENT, body)
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Typography.fit_line(figure, 33, 16)
	text_at(caption, Rect2(x, y + 51, width, 30), 20, MUTED, body).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func list_canvas(y: float, height: float, content_height: float) -> Control:
	scroll = Motion.WheelList.new()
	scroll.position = Vector2(0, y)
	scroll.size = Vector2(1180, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var canvas := Control.new()
	canvas.custom_minimum_size = Vector2(1156, content_height)
	scroll.add_child(canvas)
	return canvas

func build_overview() -> void:
	Art.member(body, Rect2(-8,-12,1182,188))
	portrait = Portrait.new()
	portrait.configure(int(session.player_profile.avatar))
	portrait.position = Vector2(28, 12)
	portrait.size = Vector2(140, 140)
	body.add_child(portrait)
	var nickname := text_at(str(session.player_profile.get("nickname", "玩家")), Rect2(194, 0, 530, 57), 38, Color("fff0ce"), body)
	Typography.fit_line(nickname,38,20)
	nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label = text_at(str(session.player_profile.title) if not str(session.player_profile.title).is_empty() else "尚未佩戴称号", Rect2(194, 62, 520, 36), 21, Color("f2d499"), body)
	Art.skin(control_button("更换头像", Rect2(194, 104, 172, 46), func(): select_section("avatars"), "ChooseAvatar", body), Art.BRASS)
	currency_icon("chips", "ProfileChipIcon", Rect2(0.614, 0.047, 0.046, 0.068), body)
	text_at("可用筹码", Rect2(798, 44, 230, 32), 21, Color("ffe5b8"), body)
	chips_label = text_at(number(session.balance), Rect2(733, 81, 266, 54), 36, Color("fff2cb"), body)
	Typography.fit_line(chips_label,36,17)
	var p: Dictionary = session.player_profile
	metric_cell("已结算参与", number(Profile.metric(p, "participations")), 0, 186)
	metric_cell("已达成成就", "%s / %s" % [Profile.ACHIEVEMENTS.filter(func(item): return p.achievements.has(item[0])).size(), Profile.ACHIEVEMENTS.size()], 300, 186)
	metric_cell("成就筹码到账", number(int(p.reward_total)), 600, 186)
	metric_cell("已解锁称号", str(unlocked_count()), 900, 186, 250)
	for x in [285, 585, 885]:
		surface(Rect2(x, 194, 1, 66), Color("c4aa83"), 0, body)
	var columns := [20, 196, 382, 648, 992]
	var widths := [165, 155, 240, 302, 150]
	var captions := ["玩法", "结算次数", "累计下注", "实际净变化", "最长连胜"]
	for i in captions.size():
		text_at(captions[i], Rect2(columns[i], 303, widths[i], 30), 20, MUTED, body).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var row := 0
	for id in Profile.GAME_NAMES:
		var stats: Dictionary = p.games[id]
		var y := float(345 + row * 48)
		var net: int = int(stats.net) if id == "doudizhu" else int(stats.returned) - int(stats.wagered)
		var fields := [Profile.GAME_NAMES[id], number(int(stats.count)), "—" if id == "doudizhu" else number(int(stats.wagered)), signed(net) + (" 现金" if id == "doudizhu" else " 筹码"), str(int(stats.best_win_streak))]
		if row % 2 == 0:
			surface(Rect2(-3, y, 1170, 41), Color("8a5b241b"), 3, body)
		Art.art(body,20 + ["blackjack","dice","slots","doudizhu"].find(id),Rect2(14,y,40,40))
		for i in fields.size():
			var field := text_at(fields[i], Rect2(columns[i], y, widths[i], 40), 22, GREEN if i == 3 and net > 0 else INK, body)
			if i == 0: field.position.x += 46
			if i > 0: field.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			Typography.fit_line(field,22,15)
		row += 1
	text_at("最近 20 条结算", Rect2(0, 552, 800, 38), 25, INK, body)
	if p.recent.is_empty():
		Art.art(body, 12, Rect2(862, 585, 176, 148))
		text_at("尚无已结算记录", Rect2(28, 627, 1050, 48), 26, INK, body)
		text_at("完成一局已开放玩法后，战绩会出现在这里。", Rect2(28, 683, 1050, 40), 20, MUTED, body)
		return
	var canvas := list_canvas(606, 159, p.recent.size() * 65)
	for i in p.recent.size():
		var entry: Dictionary = p.recent[i]
		var y := float(i * 65)
		text_at(stamp(entry.at), Rect2(0, y, 260, 52), 17, MUTED, canvas)
		text_at("%s · 第%s局" % [Profile.GAME_NAMES[entry.game], int(entry.number)], Rect2(270, y, 260, 52), 20, INK, canvas)
		text_at(entry.result, Rect2(545, y, 155, 52), 21, INK, canvas)
		text_at(("地主" if entry.role == "landlord" else "农民") if entry.game == "doudizhu" else "下注 " + number(int(entry.stake)), Rect2(710, y, 220, 52), 19, MUTED, canvas)
		text_at(signed(int(entry.net)), Rect2(950, y, 200, 52), 24, GREEN if entry.net > 0 else ACCENT, canvas)

func build_stats() -> void:
	heading("分玩法战绩", "各玩法独立统计 · 下注、返还与净变化只统计已结算结果")
	var ids := ["blackjack", "dice", "slots", "doudizhu"]
	for i in ids.size():
		var id: String = ids[i]
		var b := control_button(Profile.GAME_NAMES[id], Rect2(i * 235, 94, 215, 46), func(): game = id; refresh(), "StatsGame_" + id, body)
		Art.skin(b,Art.BRASS if id == game else Art.LEATHER)
		b.icon = Art.sprite(20+i)
		b.add_theme_constant_override("icon_max_width",34)
	var stats: Dictionary = session.player_profile.games[game]
	var labels := ["已结算手数", "胜 / 平 / 负", "天然 21 点", "玩家爆牌", "分牌后赢手", "最长连胜"]
	var values := [number(int(stats.count)), "%s / %s / %s" % [int(stats.wins), int(stats.draws), int(stats.losses)], number(int(stats.naturals)), number(int(stats.busts)), number(int(stats.split_wins)), number(int(stats.best_streak))]
	if game == "slots":
		labels = ["已完成转数", "获得派彩转数", "百搭参与中奖", "散彩奖励", "最高派彩 / 对应倍数", "连续派彩纪录"]
		values = [number(int(stats.count)), number(int(stats.payouts)), number(int(stats.wilds)), number(int(stats.scatters)), "%s / %.1f×" % [number(int(stats.max_payout)), stats.max_multiple], number(int(stats.best_streak))]
	elif game == "dice":
		labels = ["已结算局数", "猜中 / 猜错", "正确押中和（14点）", "连续猜中纪录", "", ""]
		values = [number(int(stats.count)), "%s / %s" % [int(stats.wins), int(stats.losses)], number(int(stats.sevens)), number(int(stats.best_streak)), "", ""]
	elif game == "doudizhu":
		labels = ["已结算局数", "获胜 / 失利", "地主获胜", "农民获胜", "最长连胜", ""]
		values = [number(int(stats.count)), "%s / %s" % [int(stats.wins), int(stats.losses)], number(int(stats.landlord_wins)), number(int(stats.farmer_wins)), number(int(stats.best_streak)), ""]
	for i in 6:
		metric_cell(labels[i], values[i], (i % 3) * 390, 175 + (i / 3) * 120, 375)
	metric_cell("累计下注", "—" if game == "doudizhu" else number(int(stats.wagered)), 0, 445, 360)
	metric_cell("累计返还", "—" if game == "doudizhu" else number(int(stats.returned)), 390, 445, 360)
	metric_cell("净现金变化" if game == "doudizhu" else "净筹码变化", signed(int(stats.net) if game == "doudizhu" else int(stats.returned) - int(stats.wagered)), 780, 445, 360)
	var rate := "—" if int(stats.count) == 0 else "%.1f%%" % (100.0 * float(stats.payouts if game == "slots" else stats.wins) / float(stats.count))
	text_at(("派彩率 " if game == "slots" else "胜率 ") + rate, Rect2(0, 565, 1140, 40), 23, ACCENT, body)
	var note := "分牌暂未开放，相关统计保持为 0。"
	if game == "slots": note = "当前规则没有百搭和散彩，相关统计保持为 0；最高派彩展示该次下注对应倍数。"
	elif game == "dice": note = "四骰：小4–13、和14、大15–24；四同点为豹子，大小通杀。仅记录已结算参与。"
	elif game == "doudizhu": note = "地主与农民按净变化记账，累计下注和返还不套用其他玩法口径；仅记录真实结算。"
	text_at(note, Rect2(0, 620, 1160, 30), 17, MUTED, body)

func build_avatars() -> void:
	heading("预设头像", "13 位角色 · 每位独立背景 · 点击即保存")
	for i in Profile.AVATAR_IDS.size():
		var id: int = Profile.AVATAR_IDS[i]
		var x := float((i % 5) * 232 + (232 if i >= 10 else 0))
		var y := float(95 + (i / 5) * 180)
		var b := control_button("", Rect2(x, y, 214, 170), func(): session.set_avatar(id), "Avatar_%02d" % id, body)
		if int(session.player_profile.avatar) == id:
			var selected := StyleBoxFlat.new()
			selected.bg_color = Color("d7c59d")
			selected.border_color = ACCENT
			selected.set_border_width_all(2)
			selected.set_corner_radius_all(14)
			selected.corner_detail = 16
			b.add_theme_stylebox_override("normal", selected)
		b.tooltip_text = "选择头像 %02d" % id
		var texture := Portrait.new()
		texture.configure(id, int(session.player_profile.avatar) == id)
		texture.position = Vector2(7, 5)
		texture.size = Vector2(137, 137)
		b.add_child(texture)
		var active := int(session.player_profile.avatar) == id
		text_at("%02d" % id, Rect2(153, 22, 58, 30), 22, INK if active else Color("fff2d6"), b)
		text_at("已选" if int(session.player_profile.avatar) == id else "选择", Rect2(153, 66, 58, 28), 17, ACCENT if active else Color("ffdfaa"), b)
		text_at(Portrait.DESIGNS[id][0], Rect2(15, 142, 195, 26), 17, ACCENT if active else Color("ffdfaa"), b)

var achievement_difficulty := 0
var achievement_game := "全部玩法"
var achievement_completed_only := false

func build_achievements() -> void:
	heading("成就", "按顺序完成多步挑战，其他牌局不会打断 · 奖励自动到账")
	var levels := ["全部难度", "入门", "进阶", "挑战"]
	var categories := ["全部玩法", "综合", "21 点", "猜大小", "老虎机", "斗地主"]
	var filters := HBoxContainer.new()
	filters.position = Vector2(0, 86)
	filters.add_theme_constant_override("separation", 14)
	body.add_child(filters)
	for i in 2:
		var is_category := i == 0
		var menu := OptionButton.new()
		Motion.bind_field(menu)
		menu.name = "AchievementCategory" if is_category else "AchievementDifficulty"
		menu.custom_minimum_size = Vector2(170, 42)
		menu.add_theme_font_size_override("font_size", 20)
		for state in ["normal", "hover", "pressed", "focus"]:
			var skin := StyleBoxFlat.new()
			skin.bg_color = Color("1d4035") if state == "normal" else Color("2b5445")
			skin.border_color = Color("ac884b") if state == "normal" else Color("d4af65")
			skin.set_corner_radius_all(7)
			skin.set_border_width_all(1 if state == "normal" else 2)
			skin.content_margin_left = 13
			skin.content_margin_right = 11
			menu.add_theme_stylebox_override(state, skin)
		menu.add_theme_color_override("font_color", Color("ffe6b2"))
		for option in (categories if is_category else levels):
			menu.add_item(option)
		menu.select(categories.find(achievement_game) if is_category else achievement_difficulty)
		menu.item_selected.connect(func(index: int):
			if is_category:
				achievement_game = categories[index]
			else:
				achievement_difficulty = index
			scroll.scroll_vertical = 0
			refresh())
		filters.add_child(menu)
	var status_filter := OptionButton.new()
	Motion.bind_field(status_filter)
	status_filter.name = "AchievementCompletion"
	status_filter.theme = filters.get_child(0).theme
	status_filter.custom_minimum_size = Vector2(170, 42)
	status_filter.add_theme_font_size_override("font_size", 20)
	var category_filter := filters.get_child(0) as OptionButton
	for state in ["normal", "hover", "pressed", "focus"]:
		status_filter.add_theme_stylebox_override(state, category_filter.get_theme_stylebox(state))
	status_filter.add_theme_color_override("font_color", Color("ffe6b2"))
	status_filter.add_item("全部状态")
	status_filter.add_item("已达成")
	status_filter.select(1 if achievement_completed_only else 0)
	status_filter.item_selected.connect(func(index: int):
		achievement_completed_only = index == 1
		scroll.scroll_vertical = 0
		refresh())
	filters.add_child(status_filter)
	var entries := Profile.ACHIEVEMENTS.filter(func(item):
		if achievement_completed_only and not session.player_profile.achievements.has(item[0]):
			return false
		return (achievement_difficulty == 0 or item[8] == achievement_difficulty) and (achievement_game == "全部玩法" or item[7] == achievement_game))
	var public_entries := entries.filter(func(item): return not item[9])
	var hidden_entries := entries.filter(func(item): return item[9])
	var hidden_start := ceilf(public_entries.size() / 2.0) * 203
	var height := hidden_start
	if not hidden_entries.is_empty():
		height += 46 + ceilf(hidden_entries.size() / 2.0) * 203
	var canvas := list_canvas(142, 601, height)
	if entries.is_empty():
		text_at("当前筛选下没有成就", Rect2(12, 154, 520, 44), 22, MUTED, body)
	if not hidden_entries.is_empty():
		text_at("隐藏成就", Rect2(12, hidden_start, 520, 34), 22, ACCENT, canvas)
	public_entries.append_array(hidden_entries)
	var public_count := public_entries.size() - hidden_entries.size()
	for i in public_entries.size():
		var item: Array = public_entries[i]
		var grid_index := i - public_count if item[9] else i
		var x := float(grid_index % 2) * 580
		var y: float = floorf(grid_index / 2.0) * 203 + (hidden_start + 46.0 if item[9] else 0.0)
		var p: Dictionary = session.player_profile
		var completed: bool = p.achievements.has(item[0])
		var claimed: bool = completed and p.achievements[item[0]].claimed
		var frame := surface(Rect2(x, y, 562, 187), Color("ebcf95") if completed else Color("f2e4cc"), 14, canvas)
		var edge: StyleBoxFlat = frame.get_theme_stylebox("panel")
		edge.set_border_width_all(2)
		edge.border_color = Color("a47631") if completed else Color("b39872")
		edge.shadow_color = Color(0.29, 0.16, 0.07, 0.19)
		edge.shadow_size = 4
		edge.shadow_offset = Vector2(0, 2)
		Art.art(canvas,28-clampi(int(item[8]),1,3),Rect2(x+12,y+5,48,46),Color.WHITE if completed else Color(.76,.74,.70))
		text_at("隐藏成就" if item[9] and not completed else item[1], Rect2(x + 68, y + 10, 472, 36), 24, ACCENT if completed else INK, canvas)
		text_at("达成后揭晓" if item[9] and not completed else item[2], Rect2(x + 20, y + 53, 522, 61), 17, MUTED, canvas).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if item[9] and not completed: continue
		var reward := "收藏成就" if item[3] == 0 else "%s %s" % [item[3], "现金" if item[10] == "cash" else "筹码"]
		if int(item[6]) > 1:
			var ordered: bool = Profile.ChallengeCatalog.ROUTES.has(item[0])
			var progress := int(item[6]) if completed else mini(Profile.metric(p, item[5]), int(item[6]))
			reward = "%d / %d %s · %s" % [progress, item[6], "步" if ordered else "种", reward]
		text_at(reward, Rect2(x + 20, y + 116, 348, 28), 17, INK, canvas)
		var detail: String = item[7] + " · " + levels[item[8]] + (" · 解锁「%s」" % item[4] if not str(item[4]).is_empty() else "")
		if completed: detail = stamp(p.achievements[item[0]].completed_at) + (" · " + detail if not detail.is_empty() else "")
		Typography.fit_line(text_at(detail, Rect2(x + 20, y + 151, 525, 27), 18, MUTED, canvas),19,14)
		var state := "已到账" if claimed else ("待到账" if completed else "未达成")
		if item[3] == 0:
			state = "已解锁" if completed else "未达成"
		var label := text_at(state, Rect2(x + 398, y + 116, 144, 34), 18, INK, canvas)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func unlocked_count() -> int:
	var count := 0
	for item in Profile.ALL_ACHIEVEMENTS:
		if not str(item[4]).is_empty() and Profile.title_unlocked(session.player_profile, item[4]): count += 1
	return count

func build_titles() -> void:
	heading("称号", "仅用于身份展示 · 同时佩戴一个 · 更换不会重复获得奖励")
	var titles := Profile.ALL_ACHIEVEMENTS.filter(func(item):
		var earned: bool = session.player_profile.achievements.has(item[0])
		return not str(item[4]).is_empty() and (earned or (item in Profile.ACHIEVEMENTS and not item[9])))
	var canvas := list_canvas(94, 620, ceilf(titles.size() / 2.0) * 126)
	var index := 0
	for item in titles:
		var title: String = item[4]
		if title.is_empty(): continue
		var x := float((index % 2) * 580)
		var y := floorf(index / 2.0) * 126
		var unlocked := Profile.title_unlocked(session.player_profile, title)
		var equipped: bool = session.player_profile.title == title
		surface(Rect2(x, y, 562, 108), Color("ecd39bbf") if unlocked else Color("c8a87e44"), 6, canvas)
		Art.art(canvas,25 if unlocked else 26,Rect2(x+12,y+19,64,66))
		text_at(title, Rect2(x + 86, y + 14, 302, 35), 25, ACCENT if unlocked else MUTED, canvas)
		text_at("成就 · " + str(item[1]), Rect2(x + 86, y + 58, 302, 28), 17, MUTED, canvas)
		var b := control_button("卸下" if equipped else ("佩戴" if unlocked else "未解锁"), Rect2(x + 400, y + 33, 140, 42), func(): session.equip_title("" if equipped else title), "Equip_" + str(item[0]), canvas)
		if equipped: Art.skin(b, Art.BRASS)
		b.disabled = not unlocked
		index += 1
