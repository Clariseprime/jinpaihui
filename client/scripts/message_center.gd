extends ColorRect

const Art = preload("res://scripts/club_atelier.gd")
const Motion = preload("res://scripts/ui_motion.gd")
const Letter = preload("res://assets/atelier/mail.png")
const Ink := Color("41281e")
const Gold := Color("ffe2a4")
const Jade := Color("175447")
var host
var c
var frame: Control
var content: Control
var tab := "mail"
var selected := ""
var entry: LineEdit
var tip: Label
var pending := false
var previous := ""
var elapsed := 0.0
var scroll_y := 0
var list: ScrollContainer
var result := ""

func place(node: Control,parent: Control,r: Rect2) -> void:
	parent.add_child(node)
	node.position = r.position
	node.size = r.size

func label(parent: Control,value: String,r: Rect2,px: int,tint: Color,center := false) -> Label:
	var l := Label.new()
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = value
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	place(l,parent,r)
	return l

func button(parent: Control,title: String,r: Rect2,cb: Callable,finish := 5,quiet := false) -> Button:
	var b := Button.new()
	b.text = title
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",23)
	Art.skin(b,finish,quiet)
	if quiet:
		for state in ["hover","pressed","hover_pressed"]:
			var style := b.get_theme_stylebox(state) as StyleBoxTexture
			style.texture = Art.sprite(Art.RUBY)
			style.modulate_color = Color(1,1,1,.82 if state == "hover" else 1.0)
	Motion.bind_button(b)
	place(b,parent,r)
	b.pressed.connect(cb)
	return b

func envelope(parent: Control,r: Rect2) -> void:
	var icon := TextureRect.new()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = Letter
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	place(icon,parent,r)

func build(panel,initial: String,id: String) -> void:
	host = panel
	c = host.client
	color = Color("10091078")
	theme = Theme.new()
	theme.default_font = preload("res://assets/club_ui_font.tres")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame = Control.new()
	add_child(frame)
	frame.set_anchors_preset(PRESET_CENTER)
	frame.size = Vector2(1240,726)
	# 在大厅余额栏与底部导航之间保留可视间隔。
	frame.pivot_offset = frame.size*.5
	frame.scale = Vector2.ONE*.925
	frame.position = (size-frame.size)*.5
	Art.art(frame,Art.WALNUT,Rect2(0,0,1240,726))
	Art.art(frame,Art.LEATHER,Rect2(9,9,1222,708))
	envelope(frame,Rect2(40,34,90,55))
	label(frame,"消息中心",Rect2(147,26,210,67),37,Gold)
	button(frame,"关闭",Rect2(1080,30,122,58),host.back,Art.LEATHER,true).name = "CloseInbox"
	tab = initial
	selected = id
	draw_page()
	Motion.open_panel(frame)
	if tab == "mail" and not c.app.test_mode:
		c.inbox.refresh(c)

func rows() -> Array:
	return c.inbox.letters() if tab == "mail" else c.inbox.announcements(c)

func signature() -> String:
	return JSON.stringify([rows(),c.inbox.news_count(c) if tab == "mail" else c.inbox.mail_count(),c.inbox.hint,c.inbox.loading,c.state.token != "",c.verified])

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < .6 or pending or not is_instance_valid(c) or tab == "code":
		return
	elapsed = 0
	if previous != signature():
		draw_page()

func switch_to(next: String,id := "") -> void:
	if pending:
		return
	if next != tab:
		scroll_y = 0
		list = null
	tab = next
	selected = id
	result = ""
	draw_page()

func draw_page() -> void:
	if is_instance_valid(list):
		scroll_y = list.scroll_vertical
	if is_instance_valid(content):
		frame.remove_child(content)
		content.queue_free()
	content = Control.new()
	place(content,frame,Rect2(0,0,1240,726))
	content.mouse_filter = MOUSE_FILTER_IGNORE
	previous = signature()
	for i in 3:
		var key: String = ["mail","news","code"][i]
		var title: String = ["我的邮件","系统公告","在线兑换"][i]
		var btn := button(content,title,Rect2(395+i*190,29,172,60),switch_to.bind(key,""),Art.BRASS if key == tab else Art.LEATHER,key != tab)
		btn.name = key
		btn.disabled = pending
		if key != tab and key != "code":
			var number: int = c.inbox.mail_count() if key == "mail" else c.inbox.news_count(c)
			if number > 0:
				btn.text += " · "+str(mini(number,99))
	Art.art(content,Art.PAPER,Rect2(425,112,778,570))
	tip = label(content,result,Rect2(454,618,714,43),20,Jade,true)
	if tab == "code":
		draw_code()
		return
	var data := rows()
	var current := {}
	if not data.is_empty():
		current = data[0]
		for r in data:
			if r.id == selected:
				current = r
		selected = current.id
		c.inbox.mark(tab,selected)
	label(content,("收件箱" if tab == "mail" else "公告栏")+"   ·   "+str(data.size()),Rect2(45,114,216,51),23,Gold)
	button(content,"刷新",Rect2(295,113,102,52),refresh,Art.LEATHER,true)
	list = ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	place(list,content,Rect2(34,179,372,492))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",6)
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_child(stack)
	for row in data:
		var chosen: bool = row.id == selected
		var b := button(stack,"",Rect2(),switch_to.bind(tab,row.id),Art.RUBY if chosen else Art.LEATHER,not chosen)
		b.custom_minimum_size.y = 98
		b.tooltip_text = row.title
		if tab == "mail":
			envelope(b,Rect2(19,26,64,44))
		else:
			Art.art(b,28,Rect2(20,17,57,62))
		label(b,row.title,Rect2(91,10,241,41),23,Color("fff1d4"))
		var state := "已读" if c.inbox.seen.has(tab+"/"+row.id) else "未读"
		if tab == "mail" and row.coins > 0:
			state = "已领取" if row.claimed else "附件待领取"
		label(b,state,Rect2(91,51,242,32),18,Gold if state in ["未读","附件待领取"] else Color("d3c1a7"))
	list.set_deferred("scroll_vertical",scroll_y)
	if current.is_empty():
		envelope(content,Rect2(695,233,242,125))
		var empty := "暂无公告" if tab == "news" else "暂无邮件"
		if tab == "mail":
			if c.state.token == "":
				empty = "登录后查看专属邮件"
				button(content,"登录 / 注册",Rect2(695,465,234,64),host.login)
			elif c.inbox.loading:
				empty = "正在收取邮件…"
			elif c.inbox.hint != "":
				empty = c.inbox.hint
		label(content,empty,Rect2(471,370,687,73),28,Ink,true)
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	place(scroll,content,Rect2(488,164,653,323 if tab == "mail" else 402))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",15)
	scroll.add_child(column)
	for pair in [[current.title,32],[current.content,24]]:
		var text := label(column,pair[0],Rect2(),pair[1],Ink)
		text.clip_text = false
		text.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_constant_override("line_spacing",6)
	if tab == "mail":
		var coins := int(current.coins)
		if coins > 0:
			Art.art(content,10,Rect2(483,513,106,89))
			label(content,"%s 筹码" % preload("res://scripts/amount_format.gd").number(coins),Rect2(603,519,292,74),29,Ink)
		if current.claimed:
			label(content,"已领取" if coins > 0 else "已确认",Rect2(915,520,215,66),26,Jade,true)
		else:
			button(content,"领取附件" if coins > 0 else "确认收信",Rect2(914,520,215,66),submit).name = "TakeMail"
	if result == "":
		var until := str(current.get("end",""))
		if until != "":
			tip.text = "有效期至  "+Time.get_datetime_string_from_unix_time(int(c.Rules.timestamp(until))+28800,true).left(16)+"  北京时间"
		if tab == "mail" and c.inbox.hint != "":
			tip.text = c.inbox.hint

func draw_code() -> void:
	Art.art(content,10,Rect2(59,205,319,272))
	label(content,"会所礼遇",Rect2(42,483,342,62),32,Gold,true)
	label(content,"在线兑换码",Rect2(482,200,662,65),36,Ink,true)
	label(content,"奖励发放至当前登录账号，每个账号限领一次",Rect2(472,275,683,50),22,Ink,true)
	entry = LineEdit.new()
	entry.max_length = 64
	entry.placeholder_text = "请输入在线兑换码"
	entry.alignment = HORIZONTAL_ALIGNMENT_CENTER
	entry.add_theme_font_size_override("font_size",25)
	for key in ["normal","focus","read_only"]:
		var style := StyleBoxTexture.new()
		style.texture = Art.sprite(Art.LEATHER)
		style.set_texture_margin_all(15)
		entry.add_theme_stylebox_override(key,style)
	entry.add_theme_color_override("font_color",Gold)
	entry.add_theme_color_override("font_placeholder_color",Color("e4d8ba"))
	place(entry,content,Rect2(536,355,554,76))
	Motion.bind_field(entry)
	entry.text_submitted.connect(func(_value): submit())
	var signed: bool = c.state.token != ""
	if not signed:
		tip.text = "请先回到大厅登录" if not c.can_switch() else "登录后可使用在线兑换码"
	entry.editable = signed
	button(content,"确认兑换" if signed else "登录 / 注册",Rect2(685,481,252,70),submit if signed else host.login).name = "TakeCode"
	if signed:
		entry.grab_focus()

func refresh() -> void:
	if pending or c.app.test_mode:
		return
	c.refresh_at = 0
	c.inbox.next_poll = 0
	c.manual_sync()
	tip.text = "正在刷新…"
	previous = ""

func submit() -> void:
	if pending or c.claiming or c.app.test_mode:
		return
	pending = true
	tip.text = "正在核对领取记录…"
	var code := entry.text.strip_edges() if tab == "code" else selected
	if tab == "code":
		entry.editable = false
	var answer: String = await c.inbox.take(c,tab,code)
	if not is_inside_tree() or host.shade != self:
		return
	pending = false
	result = answer
	if tab == "mail":
		draw_page()
	else:
		entry.editable = true
		tip.text = result
		if result.begins_with("领取成功") or result.begins_with("已领取"):
			entry.clear()
