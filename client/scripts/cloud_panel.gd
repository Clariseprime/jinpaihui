extends CanvasLayer

const Art = preload("res://scripts/club_atelier.gd")
const Motion = preload("res://scripts/ui_motion.gd")
var client
var shade: ColorRect
var box: VBoxContainer
var mode := ""
var pending_update := false
var signature := ""
var elapsed := 0.0
var message: Label
var feedback_until := 0

func center(tab := "mail", id := "") -> void:
	if client.claiming or client.signing_out:
		return
	if is_instance_valid(shade):
		shade.queue_free()
	mode = "inbox"
	layer = 115
	var view := preload("res://scripts/message_center.gd").new()
	add_child(view)
	shade = view
	view.build(self,tab,id)

# 在游戏窗口内显示，不创建新窗口或暂停游戏。
func _open(kind: String, title: String) -> void:
	if is_instance_valid(shade):
		shade.queue_free()
	mode = kind
	layer = 115
	shade = ColorRect.new()
	var skin := Theme.new()
	skin.default_font = preload("res://assets/club_ui_font.tres")
	shade.theme = skin
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("100910cb")
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	var style := StyleBoxTexture.new()
	style.texture = Art.sprite(Art.LEATHER)
	style.modulate_color = Color("b2babc")
	style.set_texture_margin_all(12)
	style.set_content_margin_all(42)
	frame.add_theme_stylebox_override("panel",style)
	if kind == "login":
		var room := TextureRect.new()
		room.texture = preload("res://assets/ui/cinematic_title_room_v1.png")
		room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		room.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		room.modulate = Color("998486")
		shade.add_child(room)
		room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var portrait := TextureRect.new()
		portrait.texture = preload("res://assets/cast_nocturne/role1.png")
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shade.add_child(portrait)
		portrait.set_anchor_and_offset(SIDE_LEFT,.055,0)
		portrait.set_anchor_and_offset(SIDE_RIGHT,.50,0)
		portrait.set_anchor_and_offset(SIDE_BOTTOM,1.48,0)
		shade.move_child(center,-1)
		center.anchor_left = .43
		center.anchor_right = .97
	center.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(550,612) if kind == "login" else Vector2(680,520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",14)
	scroll.add_child(box)
	var heading := _text(title,39)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color",Color("ffe1a1"))
	var rule := TextureRect.new()
	rule.texture = preload("res://assets/shop/rework_rule.svg")
	rule.custom_minimum_size.y = 14
	rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rule.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(rule)
	message = _text(client.status,20)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 内容容器在首帧排版，入场动画仅作用于外层，保留居中位置。
	Motion.open_panel(shade)

func _text(value: String, size := 23) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color",Color("ffe1ab"))
	label.add_theme_font_size_override("font_size",size)
	box.add_child(label)
	return label

func _button(title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 58
	Art.skin(button,Art.BRASS if title == "登录" or title.begins_with("领取 ") else Art.RUBY, title in ["继续本地游戏","返回活动中心","稍后再说","取消"])
	Motion.bind_button(button)
	button.add_theme_font_size_override("font_size",23)
	button.pressed.connect(action)
	box.add_child(button)
	return button

func back() -> void:
	if mode == "login" and client.cloud_only and client.state.token == "":
		return
	if mode == "login":
		client.cancel_login()
	if not client.claiming and not client.signing_out:
		close()

func confirm_exit(switching: bool) -> void:
	_open("exit","切换账号" if switching else "退出登录")
	_text("当前账号  " + str(client.state.user).left(36))
	_text("退出后返回登录界面。请先确认云端进度已同步。")
	_button("确认切换" if switching else "确认退出",_exit_account.bind(switching,false))
	var offline := _button("仅在本机退出",_exit_account.bind(switching,true))
	offline.name = "OfflineExit"
	offline.hide()
	_button("取消",back)

func _exit_account(switching: bool, local_only: bool) -> void:
	if client.signing_out:
		return
	message.text = "正在退出当前设备…"
	var reason: String = await client.logout(switching,local_only)
	if mode != "exit":
		return
	if reason == "":
		close()
	else:
		message.text = reason
		if reason.contains("仅在本机"):
			box.get_node("OfflineExit").show()

func close() -> void:
	mode = ""
	shade.queue_free()
	if pending_update:
		offer()

func login() -> void:
	if mode == "update":
		pending_update = true
	_open("login","金牌会  ·  会员登录")
	_text("登录后读取云端进度，游戏期间请保持联网。",20)
	if client.base_url.begins_with("http://"):
		var warning := _text("连接未加密，密码可能泄露。请勿复用重要密码。",22)
		warning.add_theme_color_override("font_color",Color("ffb58a"))
	var user := LineEdit.new()
	user.placeholder_text = "用户名"
	user.text = client.state.user
	var password := LineEdit.new()
	password.placeholder_text = "密码至少 6 位"
	password.secret = true
	for field in [user,password]:
		field.add_theme_font_size_override("font_size",23)
		field.custom_minimum_size.y = 62
		field.max_length = 128
		var inset := StyleBoxFlat.new()
		inset.bg_color = Color("100f13c0")
		inset.border_color = Color("b99862")
		inset.border_width_bottom = 2
		inset.content_margin_left = 18
		inset.content_margin_right = 18
		field.add_theme_stylebox_override("normal",inset)
		field.add_theme_color_override("font_placeholder_color",Color("dfc9ae"))
		box.add_child(field)
	user.text_submitted.connect(func(_value): password.grab_focus())
	password.text_submitted.connect(func(_value): _submit(user,password,false))
	_button("登录",_submit.bind(user,password,false))
	_button("注册并登录",_submit.bind(user,password,true))
	if not client.cloud_only: _button("继续本地游戏",back)

func _submit(user: LineEdit, password: LineEdit, create: bool) -> void:
	if client.busy:
		return
	message.text = "正在连接…"
	var reason: String = await client.authenticate(user.text.strip_edges(),password.text,create)
	if not is_instance_valid(password) or mode != "login":
		return
	password.clear()
	if reason == "":
		close()
	else:
		message.text = reason

func offer() -> void:
	pending_update = mode != ""
	if pending_update:
		return
	var info: Dictionary = client.update
	_open("update","发现新版本  " + info.latest_version)
	_text(str(info.get("notes","")).left(1500))
	_text(info.download_url,18)
	_text("SHA-256  " + str(info.get("sha256","")),16)
	_button("更新 · 在浏览器打开",func(): OS.shell_open(info.download_url); close())
	_button("稍后再说",close)

func events() -> void:
	_open("events","限时活动  ·  云存档")
	_button("返回活动中心",close)
	_button("邮件与公告",center)
	if client.state.token == "":
		_button("登录或注册",login)
	var rows: Array = client.events()
	signature = JSON.stringify(rows)
	if rows.is_empty():
		_text("暂时没有进行中的活动" if not client.config.is_empty() else "活动配置暂不可用，联网后自动刷新")
	for row in rows:
		box.add_child(HSeparator.new())
		_text(str(row.get("title","限时活动")).left(80),28)
		_text(str(row.get("description","")).left(500))
		var id := str(row.id)
		var amount := int(client.Rules.reward(row))
		var claimed: bool = id in client.wallet.claimed
		var caption := "领取 %d 筹码" % amount if amount > 0 else "奖励格式待确认"
		_button("已领取" if claimed else caption,_claim.bind(id)).disabled = claimed or amount <= 0

func _claim(id: String) -> void:
	if client.claiming:
		return
	var previous := shade
	message.text = "正在核对领取记录…"
	var result: String = await client.redeem(id)
	if mode != "events" or not is_instance_valid(previous) or previous != shade:
		return
	events()
	feedback_until = Time.get_ticks_msec() + 2400
	message.text = result

func refresh_events() -> void:
	if mode == "events" and not client.claiming:
		events()

func _process(delta: float) -> void:
	if mode == "events" and not client.claiming:
		if Time.get_ticks_msec() >= feedback_until and message.text != client.status:
			message.text = client.status
		elapsed += delta
		if elapsed >= 1:
			elapsed = 0
			if signature != JSON.stringify(client.events()):
				events()
