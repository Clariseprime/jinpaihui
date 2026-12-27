extends Control

const Art = preload("res://scripts/club_atelier.gd")
const Styles = preload("res://scripts/ui_style.gd")
const Release = preload("res://scripts/release_info.gd")
var app: Control
var screen: Control
var section := "display"

func _ready() -> void:
	screen = app.current
	Art.anchored(self, Art.WALNUT, Rect2(0,0,1,1),Color("866850"))
	Art.anchored(self, Art.LEATHER, Rect2(.238,.022,.748,.956),Color("bfd1d5"))
	Art.anchored(self, Art.LEATHER, Rect2(.025,.037,.186,.926),Color("ae9991"))
	Art.anchored(self, 17, Rect2(.081,.061,.074,.122))
	text("设置", Rect2(.03,.19,.175,.064), 40, Color("ffe2a8")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text("金牌会 · 游戏偏好", Rect2(.03,.254,.175,.04), 19, Color("ecd7aa")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sections := ["display", "appearance", "audio", "save", "account", "about"]
	var titles := ["画面与显示", "界面外观", "声音", "游戏存档", "账号与云存档", "关于游戏"]
	for i in sections.size():
		var key: String = sections[i]
		var button: Button = screen.small_button(titles[i], Rect2(0.039, 0.31+i*0.084, 0.158, 0.073), app.open_settings.bind(key), self)
		button.name = "SettingsTab_" + key
		button.add_theme_font_size_override("font_size", 25)
		Art.skin(button,Art.BRASS if key == section else Art.LEATHER,key != section)
	text(Release.version(), Rect2(0.03, 0.906, 0.175, 0.035), 18, Color("e9cca2")).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_child(-1).name = "SettingsVersion"
	var back: Button = screen.small_button("返回游戏", Rect2(0.039, 0.823, 0.158, 0.065), app.dismiss_modal, self)
	back.name = "CloseModal"
	Art.skin(back,Art.RUBY)
	back.add_theme_font_size_override("font_size", 23)
	var index := sections.find(section)
	text(titles[index], Rect2(0.295, 0.095, 0.58, 0.075), 42)
	var introductions := ["为你的屏幕调整清晰度与细节", "选择你喜欢的牌桌界面配色", "让每次落牌与筹码碰撞更合心意", "查看云端进度与同步状态", "每个账号拥有独立的云端存档", "版本信息与游戏说明"]
	text(introductions[index], Rect2(0.297, 0.181, 0.61, 0.045), 21, Styles.color("metal"))
	rule(0.255)
	match section:
		"display": build_display()
		"appearance": build_appearance()
		"audio": build_audio()
		"save": build_save()
		"account": build_account()
		"about": build_about()
	if section != "save": rule(0.871)
	for node in get_children():
		if node is Button and node.name in ["SaveManualSlot","LoadManualSlot","OpenSaveDirectory","ResetSaturation","QuitGame","OpenReleaseNotes","OpenPlayerHelp"]:
			Art.skin(node,Art.RUBY if node.name == "QuitGame" else (Art.BRASS if node.name in ["SaveManualSlot","OpenReleaseNotes"] else Art.LEATHER))
	if section not in ["about", "save", "account"]:
		text("画质、外观与声音自动保存", Rect2(0.297, 0.91, 0.6, 0.035), 18, Styles.color("metal"))
	app.queue_graphics_update()

func text(value: String, area: Rect2, point_size: int, color: Color = Color(-1, -1, -1)) -> Label:
	var label: Label = screen.label(value, area, point_size, color)
	label.reparent(self, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if color.r >= 0 and color.get_luminance() < 0.5:
		label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		label.add_theme_constant_override("shadow_offset_y", 0)
	return label

func rule(y: float) -> void:
	var line := ColorRect.new()
	line.color = Color(Styles.color("metal"), 0.22)
	screen.place(line, "SettingsRule", Rect2(0.297, y, 0.645, 0.0012), self)

func row(title: String, detail: String, y: float) -> void:
	text(title, Rect2(0.297, y, 0.28, 0.045), 27)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = detail
	label.add_theme_font_override("font", screen.font)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Styles.color("metal"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	screen.place(label, "SettingsHint_" + title, Rect2(0.297, y+0.052, 0.29, 0.06), self)
	label.offset_left = 0
	label.offset_top = 0
	label.offset_right = 0
	label.offset_bottom = 0

func choices(names: Array, values: Array, selected: Variant, y: float, callback: Callable, prefix: String) -> void:
	var width := 0.325 / names.size()
	for i in names.size():
		var button: Button = screen.small_button(str(names[i]), Rect2(0.617+i*width, y+0.013, width-0.008, 0.068), callback.bind(values[i]), self)
		button.name = prefix + str(i)
		button.add_theme_font_size_override("font_size", 22)
		Art.skin(button,Art.BRASS if values[i] == selected else Art.LEATHER)

func build_display() -> void:
	row("显示模式", "无边框保留窗口尺寸，隐藏系统标题栏与边框。", 0.285)
	choices(["窗口", "全屏", "无边框"], app.session.DISPLAY_MODES, app.session.display_mode, 0.285, app.change_display_mode, "DisplayMode_")
	rule(0.405)
	row("抗锯齿", "平滑界面边缘与滚筒轮廓；高倍数会增加显卡负担", 0.425)
	choices(["关闭", "2×", "4×", "8×"], [0, 2, 4, 8], int(app.session.graphics_options.msaa), 0.425, app.change_graphics_option.bind("msaa"), "Antialiasing_")
	rule(0.545)
	row("锐化", "增强老虎机滚筒图案细节，界面文字不受影响", 0.565)
	choices(["关闭", "柔和", "清晰", "强"], [0.0, 0.2, 0.4, 0.65], float(app.session.graphics_options.sharpen), 0.565, app.change_graphics_option.bind("sharpen"), "Sharpen_")
	rule(0.685)
	row("饱和度", "调整整个游戏的色彩浓淡，100%为原始色彩", 0.705)
	for mark in 21:
		var tick := ColorRect.new()
		tick.color = Color("d2b67b")
		screen.place(tick,"SaturationTick",Rect2(.624+.011*mark,.776,.00095,.012 if mark % 5 == 0 else .006),self)
	var slider := HSlider.new()
	preload("res://scripts/ui_motion.gd").bind_field(slider)
	slider.min_value = 0
	slider.max_value = 200
	slider.step = 1
	slider.value = float(app.session.graphics_options.get("saturation", 1.0)) * 100.0
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	slider.focus_mode = Control.FOCUS_ALL
	slider.tooltip_text = "拖动调节饱和度：0%灰度，100%原始，200%浓艳"
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		slider.add_theme_icon_override(state, preload("res://assets/ui/slider_thumb.svg"))
	for state in ["slider", "grabber_area", "grabber_area_highlight"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Styles.color("metal") if state != "slider" else Styles.color("raised").lightened(0.08)
		track.set_corner_radius_all(4)
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		slider.add_theme_stylebox_override(state, track)
	screen.place(slider, "SaturationSlider", Rect2(0.617, 0.722, 0.235, 0.05), self)
	slider.mouse_filter = Control.MOUSE_FILTER_STOP
	var amount := text("%d%%" % int(slider.value), Rect2(0.865, 0.716, 0.07, 0.05), 24)
	amount.name = "SaturationValue"
	slider.drag_started.connect(func(): amount.self_modulate = Color(1.22,1.12,1.02))
	slider.drag_ended.connect(func(_changed: bool): amount.self_modulate = Color.WHITE)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.offset_left = 0
	amount.offset_right = 0
	slider.value_changed.connect(func(value: float):
		amount.text = "%d%%" % int(value)
		app.preview_saturation(value / 100.0)
	)
	screen.small_button("重置", Rect2(0.865, 0.786, 0.07, 0.045), func(): slider.value = 100, self).name = "ResetSaturation"

func build_appearance() -> void:
	for i in Styles.ORDER.size():
		var key: String = Styles.ORDER[i]
		var button: Button = screen.small_button("", Rect2(0.297+i*0.222, 0.34, 0.20, 0.29), app.change_style.bind(key), self)
		button.name = "Style_"+key
		for state in ["normal", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(Styles.PROFILES[key].surface)
			box.border_color = Color(Styles.PROFILES[key].metal)
			box.set_border_width_all(3 if key == Styles.active_key else 1)
			box.set_corner_radius_all(16)
			button.add_theme_stylebox_override(state, box)
		button.add_theme_color_override("font_color", Color(Styles.PROFILES[key].text))
		Art.anchored(button,Art.LEATHER,Rect2(.018,.023,.964,.954),Color(1,1,1,.28))
		if key == Styles.active_key: Art.anchored(button,18,Rect2(.79,.01,.19,.23))
		var preview := Panel.new()
		var preview_style := StyleBoxFlat.new()
		preview_style.bg_color = Color(Styles.PROFILES[key].primary)
		preview_style.border_color = Color(Styles.PROFILES[key].metal)
		preview_style.set_border_width_all(1)
		preview_style.set_corner_radius_all(14)
		preview.add_theme_stylebox_override("panel", preview_style)
		screen.place(preview, "PalettePreview", Rect2(0.15, 0.24, 0.70, 0.32), button)
		var icon: TextureRect = screen.button_content(button, Styles.PROFILES[key].name, preload("res://assets/ui/cards.svg"), 25, 64, true)
		Styles.style_icon(icon, key)
	text("当前风格 · " + Styles.PROFILES[Styles.active_key].name, Rect2(0.297, 0.69, 0.63, 0.055), 23)
	text("只改变界面配色，保留角色、牌桌与游戏进度。", Rect2(0.297, 0.76, 0.63, 0.045), 19, Styles.color("metal"))

func build_audio() -> void:
	Art.anchored(self,24,Rect2(.702,.516,.189,.308))
	row("游戏声音", "落牌、筹码、角色语音与游戏反馈", 0.335)
	choices(["开启", "静音"], [false, true], app.session.muted, 0.335, app.change_sound, "Sound_")
	rule(0.495)
	text("声音设置会同时应用到21点与老虎机。", Rect2(0.297, 0.55, 0.63, 0.055), 22, Styles.color("metal"))

func build_account() -> void:
	var cloud = get_node("/root/ServerClient")
	if not cloud.started:
		row("本地模式","当前未连接云服务",.31)
		return
	var user := str(cloud.state.user)
	var signed: bool = cloud.state.token != ""
	var portrait := preload("res://scripts/avatar_portrait.gd").new()
	add_child(portrait)
	portrait.configure(int(app.session.player_profile.avatar))
	portrait.material.set_shader_parameter("medallion",true)
	portrait.anchor_left = .755
	portrait.anchor_right = .855
	portrait.anchor_top = .31
	portrait.anchor_bottom = .488
	var nickname := text(str(app.session.player_profile.nickname),Rect2(.7,.502,.21,.05),22)
	nickname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var uid := str(cloud.state.get("uid",""))
	var account_kind := "访客" if user == "" else ("已登录" if signed else "待重新登录")
	text("当前账号 · "+account_kind+("    UID "+uid if uid != "" else ""),Rect2(.297,.29,.44,.04),21,Styles.color("metal"))
	var username := text(user if user != "" else "本地访客",Rect2(.297,.34,.445,.079),34)
	username.clip_text = true
	username.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	username.tooltip_text = user
	var info := text("",Rect2(.297,.465,.62,.05),24,Styles.color("metal"))
	var stamp := text("",Rect2(.297,.54,.62,.045),21)
	var refresh := func():
		info.text = cloud.status
		stamp.text = "最近同步  " + cloud.last_sync()
	refresh.call()
	var timer := Timer.new()
	add_child(timer)
	timer.timeout.connect(refresh)
	timer.start(.4)
	var main: Button = screen.small_button("立即同步" if signed else "登录 / 注册",Rect2(.297,.653,.184,.072),cloud.manual_sync if signed else cloud.panel.login,self)
	Art.skin(main,Art.BRASS)
	timer.timeout.connect(func():
		if signed != (cloud.state.token != ""):
			timer.stop()
			app.open_settings.call_deferred("account"))
	if user != "":
		var switcher: Button = screen.small_button("切换账号",Rect2(.5,.653,.18,.072),cloud.panel.confirm_exit.bind(true),self)
		var leave: Button = screen.small_button("退出登录",Rect2(.698,.653,.18,.072),cloud.panel.confirm_exit.bind(false),self)
		Art.skin(switcher,Art.RUBY)
		Art.skin(leave,Art.LEATHER)
	text("请在大厅切换账号，退出前将同步云端进度。",Rect2(.297,.769,.65,.05),19)

func build_save() -> void:
	Art.anchored(self,13,Rect2(.746,.289,.143,.216))
	row("云端存档","登录后自动读取账号进度",0.285)
	row("自动同步","进度变化后自动上传，断网暂停游戏",0.425)
	var client = get_node_or_null("/root/ServerClient")
	if client != null and client.started:
		var info := text("",Rect2(.297,.55,.62,.07),22,Styles.color("metal"))
		var update := func():
			info.text = client.status + "    上次同步  " + client.last_sync()
		update.call()
		var timer := Timer.new()
		add_child(timer)
		timer.timeout.connect(update)
		timer.start(1)
		screen.small_button("立即同步",Rect2(.297,.68,.22,.067),client.manual_sync,self)
	text("退出游戏前请等待同步完成。",Rect2(.297,.8,.62,.05),19,Styles.color("metal"))

func build_about() -> void:
	Art.anchored(self,18,Rect2(.688,.318,.214,.323))
	text("金牌会", Rect2(0.297, 0.32, 0.63, 0.06), 31)
	text("当前版本  "+Release.version(), Rect2(0.297, 0.405, 0.63, 0.05), 24)
	text("免费娱乐筹码 · 云端保存\n庄家软17要牌 · Blackjack 3:2\n加倍、超级加倍各限一次 · 不自动停牌", Rect2(0.297, 0.50, 0.63, 0.18), 23, Styles.color("metal"))
	screen.small_button("更新日志", Rect2(0.297, 0.735, 0.19, 0.066), app.open_release_notes, self).name = "OpenReleaseNotes"
	screen.small_button("玩法与认证帮助", Rect2(0.515, 0.735, 0.21, 0.066), app.open_player_help, self).name = "OpenPlayerHelp"
	screen.small_button("关闭游戏", Rect2(0.745, 0.735, 0.19, 0.066), app.quit_from_settings, self).name = "QuitGame"
