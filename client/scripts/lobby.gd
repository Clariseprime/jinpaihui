extends "res://scripts/screen_base.gd"

signal play_requested
signal slots_requested
signal dice_requested
signal doudizhu_requested
signal profile_requested
signal characters_requested
signal vault_requested
signal shop_requested
signal settings_requested
signal identity_requested
signal notice_requested(message: String)
const IDENTITY_NAMES := ["新手宾客", "正式富户", "尊享大户", "顶富神豪"]
const IDENTITY_STATUS := "成长认证"
const CharacterScreen = preload("res://scripts/character_screen.gd")
const CharacterCatalog = preload("res://scripts/character_catalog.gd")
var session: Node
var balance_label: Label
var play_button: Button
var table_status: Label
var player_avatar
var player_title: Label
var player_name: Label
var member_plate: NinePatchRect
var vault_button: Button
var cash_label: Label
var cash_segment: Control
var diamond_value: Label
var identity_entry_status: Label
var identity_entry_button: Button
var lobby_actor_view: SubViewport
var lobby_actor_material: ShaderMaterial
var lobby_arm_material: ShaderMaterial
var lobby_actor_camera: Camera3D
var lobby_actor_display: TextureRect
var lobby_static_character: TextureRect
var lobby_cels := CharacterScreen.Cels.new()
var lobby_foot_shadows: Array[TextureRect] = []
var club_actor: CharacterScreen.ClubActor
var lobby_actor_mesh: MeshInstance3D
var lobby_actor_index := -1
var lobby_idle_time := 0.0
var lobby_blink_countdown := 2.7
var lobby_blink_elapsed := -1.0

func _ready() -> void:
	stage = Control.new()
	stage.size = BASE
	stage.name = "LobbySafeComposition"
	add_child(stage)
	var room := preload("res://scripts/identity_room.gd").new()
	room.configure(session)
	place(room, "LobbyRoom", Rect2(0, 0, 1, 1))
	var lighting := ColorRect.new()
	var shade := ShaderMaterial.new()
	var shade_shader := Shader.new()
	shade_shader.code = """shader_type canvas_item;
	uniform bool animate_light = false;
	void fragment() {
		vec2 q = (UV - vec2(.57,.09)) * vec2(3.7,5.3);
		float strength = .37;
		if (animate_light) {
			strength += .022 * sin(TIME * .84) + .009 * sin(TIME * 1.57);
		}
		COLOR = vec4(.04,.025,.016,strength * exp(-dot(q,q)*1.8));
	}"""
	shade.shader=shade_shader
	lighting.material=shade
	place(lighting,"ChandelierFalloff",Rect2(0,0,1,1))
	for index in 2:
		var shadow := TextureRect.new()
		shadow.texture = preload("res://assets/character_select/jade_shadow.svg")
		shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shadow.size = Vector2(76, 21)
		shadow.set_meta("ui_rest_scale", Vector2.ONE)
		place(shadow, "HostessContactShadow%d" % index, Rect2())
		lobby_foot_shadows.append(shadow)
	build_topbar()
	build_lobby_actor()
	
	build_entries()
	build_identity_entry()
	build_navigation()
	var version := label(preload("res://scripts/release_info.gd").version(),Rect2(0.86,0.978,0.112,0.022),16,Color("cfa777"))
	version.name = "AppVersion"
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	compact_ui(stage, ["LobbyRoom", "FullBodyHostess", "IdentityEntry", "ChandelierFalloff", "HostessContactShadow"])
	resized.connect(fit_safe_area)
	fit_safe_area()
	if session != null:
		session.changed.connect(refresh)
	refresh()

func build_lobby_actor() -> void:
	var display := TextureRect.new()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(display, "FullBodyHostess", Rect2(0.104, 0.143, 0.366, 0.738))
	lobby_actor_display = display
	club_actor = CharacterScreen.ClubActor.new()
	display.add_child(club_actor)
	club_actor.fit(display.size)
	lobby_static_character = TextureRect.new()
	lobby_static_character.name = "SelectedStaticCharacter"
	lobby_static_character.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lobby_static_character.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lobby_static_character.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lobby_static_character.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lobby_static_character.visible = false
	display.add_child(lobby_static_character)
	refresh_lobby_character()

func build_lobby_actor_fallback() -> void:
	lobby_actor_view = SubViewport.new()
	lobby_actor_view.name = "LobbyCharacterViewport"
	lobby_actor_view.size = Vector2i(722, 820)
	lobby_actor_view.own_world_3d = true
	lobby_actor_view.transparent_bg = true
	lobby_actor_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	stage.add_child(lobby_actor_view)
	var camera := Camera3D.new()
	camera.fov = 37.6
	camera.position = Vector3(0.0, 1.5, 4.8)
	lobby_actor_view.add_child(camera)
	lobby_actor_camera = camera
	var mesh := PlaneMesh.new()
	mesh.orientation = PlaneMesh.FACE_Z
	mesh.subdivide_width = 79
	mesh.subdivide_depth = 119
	lobby_actor_mesh = MeshInstance3D.new()
	lobby_actor_mesh.name = "SelectedIdleCharacter"
	lobby_actor_mesh.mesh = mesh
	lobby_actor_mesh.position.y = 1.5
	lobby_actor_mesh.extra_cull_margin = 2.0
	lobby_actor_view.add_child(lobby_actor_mesh)
	lobby_actor_material = ShaderMaterial.new()
	lobby_actor_material.shader = preload("res://assets/character_select/roster_motion.gdshader")
	lobby_actor_material.set_shader_parameter("atlas", load(CharacterScreen.NEW_ROSTER))
	CharacterScreen.bind_lid_art(lobby_actor_material)
	lobby_actor_mesh.material_override = lobby_actor_material
	lobby_arm_material = CharacterScreen.add_arm_layer(lobby_actor_mesh, lobby_actor_material)

func refresh_lobby_character() -> void:
	if not is_inside_tree() or not is_instance_valid(club_actor) or session == null:
		return
	var selected := clampi(int(session.selected_character), 0, CharacterCatalog.NAMES.size() - 1)
	if selected == lobby_actor_index:
		return
	lobby_actor_index = selected
	lobby_idle_time = 0.0
	if not CharacterCatalog.is_animated(selected):
		club_actor.visible = false
		club_actor.process_mode = Node.PROCESS_MODE_DISABLED
		lobby_static_character.texture = CharacterScreen.ClubActor.portrait(selected)
		lobby_static_character.visible = true
		CharacterScreen.GuestIdle.update(lobby_static_character, selected, 0.0)
		for index in lobby_foot_shadows.size():
			lobby_foot_shadows[index].visible = index == 0
		lobby_foot_shadows[0].position = lobby_actor_display.position + Vector2(lobby_actor_display.size.x * 0.5, lobby_actor_display.size.y - 22.0) - lobby_foot_shadows[0].size * Vector2(0.5, 0.57)
		return
	lobby_static_character.visible = false
	club_actor.visible = true
	club_actor.process_mode = Node.PROCESS_MODE_INHERIT
	club_actor.show_character(selected)
	for index in 2:
		var shadow := lobby_foot_shadows[index]
		shadow.position = lobby_actor_display.position + club_actor.foot_contact(index) - shadow.size * Vector2(0.5, 0.57)

func _process(delta: float) -> void:
	if lobby_actor_index < 0:
		return
	lobby_idle_time += delta
	if CharacterCatalog.is_animated(lobby_actor_index):
		club_actor.pose(lobby_idle_time, lobby_idle_time)
	else:
		CharacterScreen.GuestIdle.update(lobby_static_character, lobby_actor_index, lobby_idle_time)

func build_topbar() -> void:
	var top := Control.new()
	top.name = "LobbyTopControls"
	top.size = BASE
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.z_index = 20
	stage.add_child(top)
	player_avatar = preload("res://scripts/avatar_portrait.gd").new()
	player_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	place(player_avatar, "PlayerAvatar", header_rect(Rect2(22, 15, 108, 108)), top)
	var profile := hit_area("OpenPlayerDetails", header_rect(Rect2(26, 19, 100, 100)), func(): profile_requested.emit())
	profile.reparent(top, false)
	header_bare_button(profile)
	Motion.bind_icon_feedback(profile, player_avatar)
	profile.tooltip_text = "玩家详情 · 更换头像 / 战绩 / 成就 / 称号"
	member_plate = plate(top,"name",Rect2(130,22,306,60))
	player_name = header_text("玩家",Rect2(154,26,89,49),30,Color("ffe2a4"),top)
	player_name.name = "LobbyPlayerID"
	player_name.add_theme_font_override("font",preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	player_title = header_text("",Rect2(298,31,108,41),19,Color("ffdea1"),top)
	player_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_title.name = "LobbyPlayerTitle"
	player_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vault_button = hit_area("OpenChipVault", header_rect(Rect2(136,89,194,36)), func(): vault_requested.emit())
	vault_button.reparent(top, false)
	vault_button.set_meta("hover_scale", 1.015)
	header_bare_button(vault_button)
	plate(vault_button,"currency",Rect2(3,-1,187,38))
	var caption := header_text("筹码",Rect2(53,3,40,30),17,Color("d4a977"),vault_button)
	caption.name = "LobbyChipCaption"
	balance_label = header_text("",Rect2(91,2,87,32),22,Color("ffebc0"),vault_button)
	balance_label.name = "LobbyChipBalance"
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cash_segment = Control.new()
	place(cash_segment,"LobbyCashSegment",header_rect(Rect2(335,88,158,38)),top)
	cash_segment.mouse_filter = Control.MOUSE_FILTER_STOP
	plate(cash_segment,"wallet",Rect2(0,0,158,38))
	deco(cash_segment,"cash",Rect2(11,4,39,29))
	header_text("现金",Rect2(54,3,37,31),17,Color("fdd794"),cash_segment)
	cash_label = header_text("",Rect2(91,3,56,31),21,Color("ffebc0"),cash_segment)
	cash_label.name = "LobbyCashBalance"
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bind_currency_exchange(cash_segment, "chips", "LobbyCashExchange")
	var diamonds := Control.new()
	place(diamonds,"LobbyDiamondSegment",header_rect(Rect2(506,88,158,38)),top)
	diamonds.mouse_filter = Control.MOUSE_FILTER_STOP
	diamonds.tooltip_text = "钻石仅可兑换现金"
	plate(diamonds,"wallet",Rect2(0,0,158,38))
	deco(diamonds,"gem",Rect2(9,4,42,30))
	header_text("钻石",Rect2(55,3,37,31),17,Color("fdd794"),diamonds)
	diamond_value = header_text("0",Rect2(92,3,55,31),21,Color("ffebc0"),diamonds)
	diamond_value.name = "LobbyDiamondBalance"
	diamond_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bind_currency_exchange(diamonds, "cash", "LobbyDiamondExchange")
	var badge := preload("res://scripts/reward_badge.gd")
	var inbox := hit_area("OpenInbox",header_rect(Rect2(984,30,149,63)),open_messages)
	inbox.reparent(top,false)
	header_bare_button(inbox)
	inbox.accessibility_name = "消息中心"
	plate(inbox,"wallet",Rect2(2,5,146,54))
	var letter := TextureRect.new()
	letter.texture = preload("res://assets/atelier/mail.png")
	letter.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	letter.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inbox.add_child(letter)
	letter.position = Vector2(9,9)
	letter.size = Vector2(69,44)
	Motion.bind_icon_feedback(inbox,letter)
	header_text("消息",Rect2(82,4,65,54),25,Color("ffedcd"),inbox)
	var poll := Timer.new()
	inbox.add_child(poll)
	var cloud = get_node("/root/ServerClient")
	var update := refresh_messages.bind(inbox)
	cloud.inbox.changed.connect(update)
	poll.timeout.connect(update)
	poll.start(5.0)
	update.call()
	var utilities := [
		["OpenActivities","gift","活动",Rect2(1154,29,149,63),activity_requested.emit],
		["OpenTasks","tasks","任务",Rect2(1320,24,148,68),tasks_requested.emit],
		["OpenSettings","settings","设置",Rect2(1483,30,159,62),settings_requested.emit]
	]
	for item in utilities:
		var button := hit_area(item[0],header_rect(item[3]),item[4])
		button.reparent(top,false)
		header_bare_button(button)
		button.accessibility_name = item[2]
		button.tooltip_text = item[2]
		var emblem := deco(button,item[1],Rect2(Vector2.ZERO,button.size))
		Motion.bind_icon_feedback(button,emblem)
		if item[0] == "OpenActivities":
			badge.watch(button,session,func(): return session.activity_reward_counts().reduce(func(sum,n): return sum+n,0))
		elif item[0] == "OpenTasks":
			badge.watch(button,session,session.daily_reward_count)

func refresh_messages(inbox: Button) -> void:
	if not is_inside_tree():
		return
	var cloud = get_node("/root/ServerClient")
	if cloud.started and is_instance_valid(inbox):
		preload("res://scripts/reward_badge.gd").show_count(inbox,mini(99,cloud.inbox.count(cloud)))

func open_messages() -> void:
	var cloud = get_node("/root/ServerClient")
	if cloud.started and cloud.panel.mode == "":
		cloud.panel.center()

func plate(parent: Control, key: String, bounds: Rect2) -> NinePatchRect:
	var panel_art := NinePatchRect.new()
	panel_art.name = key
	panel_art.texture = HEADER_ART[key]
	panel_art.patch_margin_left = 48
	panel_art.patch_margin_right = 198 if key == "name" else 18
	panel_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_art.position = bounds.position
	panel_art.size = bounds.size
	parent.add_child(panel_art)
	return panel_art

const HEADER_ART := {
	"cash": preload("res://assets/lobby_games/deco/cash.png"),
	"gem": preload("res://assets/lobby_games/deco/gem.png"),
	"rank": preload("res://assets/lobby_games/deco/rank.png"),
	"name": preload("res://assets/lobby_games/deco/name.png"),
	"currency": preload("res://assets/lobby_games/deco/currency.png"),
	"wallet": preload("res://assets/lobby_games/deco/wallet.png"),
	"gift": preload("res://assets/lobby_games/deco/gift.png"),
	"tasks": preload("res://assets/lobby_games/deco/tasks.png"),
	"settings": preload("res://assets/lobby_games/deco/settings.png"),
}

func deco(parent: Control, key: String, bounds: Rect2) -> TextureRect:
	var part := TextureRect.new()
	part.name = key
	part.texture = HEADER_ART[key]
	part.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	part.position = bounds.position
	part.size = bounds.size
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(part)
	return part

func header_text(value: String, bounds: Rect2, pixels: int, color: Color, parent: Control) -> Label:
	var text := Label.new()
	text.text = value
	text.add_theme_font_override("font",font)
	text.add_theme_font_size_override("font_size",pixels)
	text.add_theme_color_override("font_color",color)
	text.clip_text = true
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.position = bounds.position
	text.size = bounds.size
	parent.add_child(text)
	return text

func header_rect(pixels: Rect2) -> Rect2:
	return Rect2(pixels.position / BASE, pixels.size / BASE)

func header_bare_button(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())

func set_render_options(options: Dictionary) -> void:
	var light := stage.get_node("ChandelierFalloff") as ColorRect
	var shader := light.material as ShaderMaterial
	shader.set_shader_parameter("animate_light", display_sweep_enabled() and int(options.get("msaa", 0)) > 0)

func display_sweep_enabled() -> bool:
	return session != null and session.graphics_quality == "high"

func build_entries() -> void:
	var names := ["21点", "老虎机", "更多游戏", "大话骰", "斗地主", "猜大小"]
	# Entry IDs stay tied to games for tutorials, keyboard navigation and resume.
	var tiles := [Rect2(953,530,371,177), Rect2(974,192,362,182), Rect2(1331,207,324,166), Rect2(966,380,691,144), Rect2(610,165,354,566), Rect2(1314,530,343,178)]
	for i in 6:
		var callback: Callable = func(): notice_requested.emit(names[i] + "暂未开放")
		if i == 0:
			callback = func(): play_requested.emit()
		elif i == 1:
			callback = func(): slots_requested.emit()
		elif i == 5:
			callback = func(): dice_requested.emit()
		elif i == 4:
			callback = func(): doudizhu_requested.emit()
		var button := preload("res://scripts/lobby_game_card.gd").new()
		button.name = "GameEntry"+str(i)
		button.position = tiles[i].position
		button.size = tiles[i].size
		button.caption = names[i]
		button.entry_index = i
		button.allow_sheen = display_sweep_enabled()
		stage.add_child(button)
		button.pressed.connect(callback)
		button.tooltip_text = "进入21点牌桌" if i == 0 else ("进入老虎机" if i == 1 else ("进入猜大小" if i == 5 else names[i] + "暂未开放"))
		if i == 4: button.tooltip_text = "进入斗地主"
		if i == 0:
			play_button = button
			table_status = button.status_label

func build_identity_entry() -> void:
	# Permanent lobby affordance; ticket ownership never controls visibility.
	var entry := Control.new()
	entry.name = "IdentityEntry"
	entry.position = Vector2(11, 252)
	entry.size = Vector2(160, 198)
	entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(entry)
	var button := hit_area("OpenIdentityCenter", Rect2(0, 0, 1, 1), func(): identity_requested.emit())
	identity_entry_button = button
	button.reparent(entry, false)
	button.anchor_left = .075
	button.anchor_right = .925
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = "身份认证中心 · " + IDENTITY_STATUS
	button.tooltip_text = "" # Caption and status are already visible; avoid covering them on hover.
	button.set_meta("hover_scale", 1.012)
	var icon := TextureRect.new()
	icon.name = "IdentityEntryIcon"
	icon.texture = preload("res://assets/lobby_games/deco/credential.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = Vector2(8, 0)
	icon.size = Vector2(123, 118)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	var highlight := func(active: bool):
		Motion.tween(icon, "identity_highlight").tween_property(icon, "modulate", Color(1.18,1.12,1.04) if active else Color.WHITE, .14)
	button.mouse_entered.connect(highlight.bind(true))
	button.mouse_exited.connect(highlight.bind(false))
	button.focus_entered.connect(highlight.bind(true))
	button.focus_exited.connect(highlight.bind(false))
	var caption := Label.new()
	caption.name = "IdentityEntryCaption"
	caption.text = "身份认证"
	caption.position = Vector2(0, 114)
	caption.size = Vector2(136, 40)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_override("font", preload("res://assets/NotoSerifCJKsc-SemiBold.otf"))
	caption.add_theme_font_size_override("font_size", 28)
	caption.add_theme_constant_override("outline_size",2)
	caption.add_theme_color_override("font_outline_color",Color("622e11"))
	caption.add_theme_color_override("font_color", Color("ffe2a4"))
	caption.add_theme_color_override("font_shadow_color", Color("241509"))
	caption.add_theme_constant_override("shadow_offset_y", 2)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(caption)
	deco(button,"rank",Rect2(8,160,121,33))
	var status := Label.new()
	identity_entry_status = status
	status.name = "IdentityEntryStatus"
	status.text = "新手宾客"
	status.position = Vector2(12, 162)
	status.size = Vector2(112, 28)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.add_theme_font_override("font", font)
	status.add_theme_font_size_override("font_size", 17)
	status.add_theme_color_override("font_color", Color("ffdb96"))
	status.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	status.add_theme_color_override("font_shadow_color", Color("1a1009"))
	status.add_theme_constant_override("shadow_offset_y", 2)
	status.add_theme_constant_override("outline_size", 1)
	status.add_theme_color_override("font_outline_color", Color(.05,.025,.01,.8))
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(status)

func build_navigation() -> void:
	var navigation := preload("res://scripts/bottom_navigation.gd").new()
	navigation.name = "BottomNavigation"
	stage.add_child(navigation)
	navigation.item_requested.connect(func(index: int):
		match index:
			0: refresh()
			1: characters_requested.emit()
			3: shop_requested.emit()
			2: finance_requested.emit()
	)

func focus_games() -> void:
	play_button.grab_focus()

func toggle_window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED else DisplayServer.WINDOW_MODE_MAXIMIZED)

func extra_width(value: Label, width: float, limit: float, pixels: int) -> float:
	var measured := value.get_theme_font("font").get_string_size(value.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	return clampf(ceilf(measured) + 3 - width,0,limit)

func fit_wallet() -> void:
	var chip_pad := extra_width(balance_label,87,142,12)
	var cash_pad := extra_width(cash_label,56,156,18)
	var gem_pad := extra_width(diamond_value,55,156,18)
	var gems := diamond_value.get_parent() as Control
	vault_button.offset_right = chip_pad
	vault_button.get_node("currency").size.x = 187 + chip_pad
	balance_label.size.x = 87 + chip_pad
	cash_segment.offset_left = chip_pad
	cash_segment.offset_right = chip_pad + cash_pad
	cash_segment.get_node("wallet").size.x = 158 + cash_pad
	cash_label.size.x = 56 + cash_pad
	gems.offset_left = chip_pad + cash_pad
	gems.offset_right = chip_pad + cash_pad + gem_pad
	gems.get_node("wallet").size.x = 158 + gem_pad
	diamond_value.size.x = 55 + gem_pad
	Typography.fit_line(balance_label,22,12)
	Typography.fit_line(cash_label,20,12)
	Typography.fit_line(diamond_value,20,12)

func refresh() -> void:
	if session == null:
		return
	refresh_lobby_character()
	var digits := preload("res://scripts/amount_format.gd").number(int(session.balance))
	balance_label.text = digits
	vault_button.tooltip_text = "筹码：%s\n点击查看我的筹码" % digits
	var cash := preload("res://scripts/amount_format.gd").number(int(session.cash_balance))
	cash_label.text = cash
	cash_segment.tooltip_text = "现金："+cash
	diamond_value.text = preload("res://scripts/amount_format.gd").number(int(session.diamond_balance))
	fit_wallet()
	diamond_value.get_parent().tooltip_text = "钻石：" + diamond_value.text + "\n钻石仅可兑换现金"
	player_avatar.configure(int(session.player_profile.avatar))
	player_avatar.material.set_shader_parameter("medallion", true)
	player_name.text = str(session.player_profile.get("nickname", "玩家"))
	var name_pad := extra_width(player_name,89,250,26)
	member_plate.size.x = 306 + name_pad
	player_title.position.x = 298 + name_pad
	player_name.size.x = 89 + name_pad
	Typography.fit_line(player_name, 30, 16)
	player_name.tooltip_text = player_name.text
	player_title.text = str(session.player_profile.title) if not str(session.player_profile.title).is_empty() else "未佩戴称号"
	Typography.fit_line(player_title,19,13)
	player_title.tooltip_text = player_title.text
	refresh_identity_entry()
	if not session.pending_result.is_empty() and not session.pending_result.get("viewed", true):
		table_status.text = "有结果可查看"
	elif not session.player.is_empty() and session.phase in ["dealing", "acting", "dealer"]:
		table_status.text = "继续本局"
	else:
		table_status.text = ""
	play_button.update_status_layout()

func refresh_identity_entry() -> void:
	if not is_instance_valid(identity_entry_status) or session == null:
		return
	var state: Variant = session.get("identity_profile")
	if not state is Dictionary or not preload("res://scripts/identity_growth.gd").valid(state):
		identity_entry_status.text = "成长认证"
		if is_instance_valid(identity_entry_button):
			identity_entry_button.accessibility_name = "身份认证中心 · 成长认证"
		return
	var growth = preload("res://scripts/identity_growth.gd")
	var view: Dictionary = growth.public_view(state)
	identity_entry_status.add_theme_color_override("font_color", [Color("f4deb4"), Color("9be2c1"), Color("c9bef5"), Color("ffdb7a")][int(state.current)])
	var ticket := str(view.get("ticket", "missing"))
	var application := str(view.get("application", "none"))
	if ticket == "available":
		identity_entry_status.text = "可申请晋阶"
	elif application == "returned":
		identity_entry_status.text = "门票已保留"
	elif str(view.get("next", "")).is_empty():
		identity_entry_status.text = "顶富神豪"
	else:
		identity_entry_status.text = str(view.get("identity", IDENTITY_NAMES[0]))
	if is_instance_valid(identity_entry_button):
		identity_entry_button.accessibility_name = "身份认证中心 · 当前身份 %s · %s" % [str(view.get("identity", IDENTITY_NAMES[0])), identity_entry_status.text]
