extends "res://scripts/screen_base.gd"

signal return_requested
signal shop_requested
signal settings_requested
signal notice_requested(message: String)

const ClubActor = preload("res://scripts/club_actor.gd")
const GuestIdle = preload("res://scripts/guest_idle.gd")
const CharacterCatalog = preload("res://scripts/character_catalog.gd")
const COLLECTION_FONT = preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
const NAV = preload("res://scripts/bottom_navigation.gd")
const ART := "res://assets/character_select/"
const BLINK_DURATION := 0.165
const GREETING_DURATION := 5.0
# Each track has its own normalized timing, bend, balance, cloth and turn.
const ACTIONS := [
	[[0.0, Vector4.ZERO], [0.19, Vector4(-0.08, -0.18, 0.0, -0.38)], [0.41, Vector4(-0.10, -0.26, 0.0, -0.72)], [0.69, Vector4(0.12, -0.08, 0.0, -0.32)], [0.96, Vector4.ZERO]],
	[[0.0, Vector4.ZERO], [0.14, Vector4(0.02, 0.26, 0.18, -0.20)], [0.34, Vector4(-0.14, -0.86, -0.32, 0.72)], [0.64, Vector4(-0.14, -0.86, -0.32, 0.72)], [0.94, Vector4.ZERO]],
	[[0.0, Vector4.ZERO], [0.23, Vector4(0.1, 0.42, 1.1, 0.26)], [0.46, Vector4(0.0, 0.28, 1.3, 0.43)], [0.68, Vector4(-0.17, -0.30, -0.19, -0.24)], [0.98, Vector4.ZERO]],
]
const ACTION_DURATIONS := [GREETING_DURATION, 5.6, 6.4, 5.8]
const ROSTER := CharacterCatalog.NAMES
const ROSTER_LINES := CharacterCatalog.LINES
const CLIPS := [
	[["侧目", 8.4, -0.018, -1.2], ["静候", 9.1, 0.0, 0.0], ["抬眼", 8.7, 0.013, 0.9]],
	[["颔首", 9.2, 0.022, 0.55], ["凝视", 8.6, 0.010, -0.8], ["静立", 9.5, 0.0, 0.0]],
	[["回眸", 8.8, -0.031, -1.4], ["稍作停留", 9.4, 0.014, 0.9], ["收回视线", 8.2, 0.025, 1.15]],
]
const EYE_CENTERS := [Vector4(271, 81, 321, 88), Vector4(268, 62, 303, 70), Vector4(239, 96, 289, 102), Vector4(205, 67, 256, 80)]
const LID_CENTERS := [Vector4(1875, 459, 2077, 462), Vector4(201, 440, 414, 438), Vector4(765, 454, 973, 451), Vector4(1327, 455, 1531, 458)]
const EYE_SHAPES := [Vector4(18.0, 5.5, 0.12, 0.09), Vector4(15.0, 5.0, 0.13, 0.09), Vector4(17.0, 5.2, 0.12, 0.10), Vector4(17.5, 5.1, 0.16, 0.13)]
const NECK_PIVOTS := [Vector2(263, 166), Vector2(255, 158), Vector2(242, 171), Vector2(211, 162)]
const FOOT_CONTACTS := [Vector4(278, 1520, 631, 1498), Vector4(306, 1513, 668, 1476), Vector4(372, 1514, 674, 1502), Vector4(217, 1511, 768, 1492)]
const NEW_ROSTER := "res://assets/character_select/roster_rebuilt.png"
const Cels = preload("res://scripts/character_cels.gd")
# Visible forearm cutouts, in the same artwork coordinates as the face tracks.
const CUFFS := [Vector2(132, 418), Vector2(423, 438), Vector2(106, 403), Vector2(48, 384)]
const ARM_TIPS := [Vector2(53, 580), Vector2(455, 582), Vector2(22, 578), Vector2(60, 569)]

var session: Node
var idle_material: ShaderMaterial
var idle_time := 0.0
var blink_countdown := 3.0
var showcase: TextureRect
var club_actor: ClubActor
var cel_player := Cels.new()
var actor_view: SubViewport
var pose_root: Node3D
var camera: Camera3D
var support_shadow: TextureRect
var step_shadow: TextureRect
var look := Vector2.ZERO
var greeting_time := 0.0
var action_index := 0
var action_rng := RandomNumberGenerator.new()
var roster_index := 0
var roster_material: ShaderMaterial
var roster_arm_material: ShaderMaterial
var sculpture: MeshInstance3D
var character_name: Label
var character_description: Label
var motion_name: Label
var roster_buttons: Array[Button] = []
var roster_art: Texture2D
var selected_button: Button
var selection_voice: AudioStreamPlayer
var static_role_art: TextureRect

func _ready() -> void:
	stage = Control.new()
	stage.size = BASE
	add_child(stage)
	add_art("CharacterBackdrop", preload(ART + "twilight_collection_room.png") as Texture2D, Rect2(0, 0, 1672, 941))
	build_stage_light()
	var shadow := preload("res://assets/character_select/jade_shadow.svg")
	support_shadow = add_art("SupportFootShadow", shadow, Rect2(0, 0, 81, 19))
	step_shadow = add_art("StepFootShadow", shadow, Rect2(0, 0, 81, 19))
	cel_player.cache_atlases = true
	build_player()
	build_information()
	action_index = action_rng.randi_range(0, ACTION_DURATIONS.size() - 1)
	choose_character(clampi(int(session.selected_character) if session != null else 0, 0, ROSTER.size() - 1))
	if session != null:
		session.changed.connect(refresh_collection)
	var nav:=NAV.new()
	nav.name="BottomNavigation"
	nav.selected_index=1
	stage.add_child(nav)
	nav.item_requested.connect(func(index: int):
		if index==0: return_requested.emit()
		elif index==3: shop_requested.emit()
		elif index==2: finance_requested.emit())
	resized.connect(fit_safe_area)
	fit_safe_area()

func add_art(node_name: String, texture: Texture2D, bounds: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture = texture
	place(art, node_name, Rect2(bounds.position / BASE, bounds.size / BASE))
	return art

func build_stage_light() -> void:
	add_stage_glow("PortraitAmbientGlow", Rect2(1010, 93, 524, 672), Color("e6a88f"), 0.085)
	add_stage_glow("FloorLight", Rect2(1004, 634, 510, 220), Color("c89372"), 0.11)
	add_stage_glow("CastShadow", Rect2(1007, 718, 382, 105), Color("261320"), 0.27)

func add_stage_glow(node_name: String, bounds: Rect2, tint: Color, opacity: float) -> void:
	var layer := ColorRect.new()
	var lighting := ShaderMaterial.new()
	lighting.shader = preload("res://assets/character_select/stage_soft_light.gdshader")
	lighting.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	lighting.set_shader_parameter("density", opacity)
	layer.material = lighting
	place(layer, node_name, Rect2(bounds.position / BASE, bounds.size / BASE))

func dress_primary_action(button: Button) -> void:
	var surface := preload("res://assets/character_select/collection_action.svg")
	var shades := {
		"normal": Color.WHITE,
		"hover": Color(1.19, 1.12, 1.05),
		"pressed": Color(0.82, 0.70, 0.72),
		"disabled": Color(0.65, 0.58, 0.58),
	}
	for state in shades:
		var style := StyleBoxTexture.new()
		style.texture = surface
		style.modulate_color = shades[state]
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			style.set_content_margin(side, 24)
		button.add_theme_stylebox_override(state, style)
	button.add_theme_constant_override("icon_max_width", 36)
	button.add_theme_constant_override("h_separation", 12)


func build_player() -> void:
	showcase = add_art("JadePlayer", null, Rect2(941, 45, 568, 748))
	club_actor = ClubActor.new()
	showcase.add_child(club_actor)
	club_actor.rig.set_shader_parameter("room_light", 1.0)
	club_actor.fit(showcase.size)
	static_role_art = TextureRect.new()
	static_role_art.name = "StaticRolePortrait"
	static_role_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	static_role_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	static_role_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	static_role_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	static_role_art.visible = false
	showcase.add_child(static_role_art)
	var inspect := hit_area("JadeCharacterChoice", Rect2(Vector2(1020, 45) / BASE, Vector2(405, 748) / BASE), acknowledge_selection)
	inspect.accessibility_name = "当前角色立绘"
	for state in ["normal", "hover", "pressed"]:
		inspect.add_theme_stylebox_override(state, StyleBoxEmpty.new())

func build_actor_fallback() -> void:
	var view := SubViewport.new()
	actor_view = view
	view.name = "JadeDepthViewport"
	view.size = Vector2i(722, 820)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	stage.add_child(view)
	camera = Camera3D.new()
	camera.fov = 37.6
	camera.position = Vector3(0.0, 1.5, 4.8)
	view.add_child(camera)
	pose_root = Node3D.new()
	view.add_child(pose_root)
	var mesh := PlaneMesh.new()
	mesh.orientation = PlaneMesh.FACE_Z
	mesh.subdivide_width = 79
	mesh.subdivide_depth = 119
	sculpture = MeshInstance3D.new()
	sculpture.name = "JadeDepthMesh"
	sculpture.mesh = mesh
	sculpture.position.y = 1.5
	sculpture.extra_cull_margin = 2.0
	pose_root.add_child(sculpture)
	idle_material = ShaderMaterial.new()
	idle_material.shader = preload("res://assets/character_select/jade_idle.gdshader")
	idle_material.set_shader_parameter("portrait_art", load(ART + "jade_player.png"))
	bind_lid_art(idle_material)
	sculpture.material_override = idle_material
	roster_material = ShaderMaterial.new()
	roster_material.shader = preload("res://assets/character_select/roster_motion.gdshader")
	roster_material.set_shader_parameter("atlas", roster_art)
	bind_lid_art(roster_material)
	roster_arm_material = add_arm_layer(sculpture, roster_material)

static func add_arm_layer(body: MeshInstance3D, material: ShaderMaterial) -> ShaderMaterial:
	var arm := MeshInstance3D.new()
	arm.name = "ForearmLayer"
	arm.mesh = body.mesh
	arm.extra_cull_margin = body.extra_cull_margin
	var layer := material.duplicate() as ShaderMaterial
	layer.set_shader_parameter("arm_layer", true)
	arm.material_override = layer
	body.add_child(arm)
	return layer

static func bind_lid_art(material: ShaderMaterial) -> void:
	material.set_shader_parameter("lid_art", load(ART + "painted_lids.png"))

static func bind_roster_face(material: ShaderMaterial, character_index: int) -> void:
	var index := character_index
	material.set_shader_parameter("column", float(index))
	material.set_shader_parameter("eye_centers", EYE_CENTERS[index])
	material.set_shader_parameter("lid_centers", LID_CENTERS[index])
	material.set_shader_parameter("eye_shape", EYE_SHAPES[index])
	material.set_shader_parameter("neck_pivot", NECK_PIVOTS[index])
	material.set_shader_parameter("cuff", CUFFS[index])
	material.set_shader_parameter("arm_tip", ARM_TIPS[index])

static func apply_forearm_pose(material: ShaderMaterial, character_index: int, pose: Vector4, phase: float) -> void:
	var start: float = [0.28, 0.44, 0.20, 0.32][character_index]
	var peak: float = [0.57, 0.67, 0.49, 0.56][character_index]
	var move := smoothstep(start, peak, phase) * (1.0 - smoothstep(peak + 0.07, 0.91, phase))
	material.set_shader_parameter("idle_pose", pose)
	material.set_shader_parameter("arm_angle", move * [0.06, -0.055, 0.068, 0.055][character_index])

static func roster_portrait(index: int, art: Texture2D, shop := false) -> AtlasTexture:
	var bust := AtlasTexture.new()
	var center: int = [208, 218, 204, 180][index]
	var width := 176 if shop else 240
	bust.atlas = art
	bust.region = Rect2(index * 384 + center - width / 2, 0, width, 240)
	return bust

func collection_style(fill: Color, edge: Color, radius: int, border: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(radius)
	return style

func collection_card_style(state: String) -> StyleBox:
	if state == "focus":
		return collection_style(Color.TRANSPARENT, Color("fff2ce"), 13, 2)
	var shade: Color = {
		"normal": Color(0.82, 0.76, 0.78),
		"hover": Color(1.03, 0.94, 0.92),
		"pressed": Color(0.82, 0.76, 0.78),
		"hover_pressed": Color(0.93, 0.86, 0.86),
		"disabled": Color(0.58, 0.55, 0.57),
	}[state]
	var style := StyleBoxTexture.new()
	style.texture = preload("res://assets/character_select/collection_portrait_plate.png")
	style.modulate_color = shade
	return style

func collection_tab_style(state: String, active: bool) -> StyleBoxFlat:
	var palette := {
		"normal": Color("45212d"),
		"hover": Color("703746"),
		"pressed": Color("71333d"),
		"focus": Color("703746"),
		"disabled": Color("3e2029"),
	}
	var edge := Color("e2b57c") if active else Color("9e6855")
	if state == "hover":
		edge = Color("f3d19b")
	var style := collection_style(palette[state], edge, 10, 1 if not active else 2)
	style.shadow_color = Color("#35110e44")
	style.shadow_size = 4 if active or state == "hover" else 1
	style.content_margin_left = 5
	style.content_margin_right = 5
	return style

func dress_button(button: Button, is_card: bool = false) -> void:
	button.add_theme_stylebox_override("normal", collection_style(Color("542a32"), Color("ad785e"), 15))
	button.add_theme_stylebox_override("hover", collection_style(Color("78414a"), Color("ecc18b"), 15, 2))
	button.add_theme_stylebox_override("pressed", collection_style(Color("71363d"), Color("ffdca3"), 15, 2))
	button.add_theme_stylebox_override("hover_pressed", collection_style(Color("793c43"), Color("ffe4ac"), 15, 2))
	button.add_theme_stylebox_override("focus", collection_style(Color.TRANSPARENT, Color("fff0c9"), 15, 2))
	button.add_theme_stylebox_override("disabled", collection_style(Color("41282d"), Color("997059"), 15))
	button.add_theme_color_override("font_color", Color("ffe8cb"))
	button.add_theme_color_override("font_disabled_color", Color("edd3b5"))
	if is_card:
		button.custom_minimum_size = Vector2(140, 184)
		var chosen := collection_style(Color("71363d"), Color("ffdda8"), 15, 2)
		chosen.shadow_color = Color("#e9a15a45")
		chosen.shadow_size = 7
		button.add_theme_stylebox_override("pressed", chosen)
		var hover := chosen.duplicate() as StyleBoxFlat
		hover.bg_color = Color("82444b")
		button.add_theme_stylebox_override("hover_pressed", hover)

func build_information() -> void:
	var collection := Panel.new()
	var material := collection_style(Color("#29121a"), Color.TRANSPARENT, 15)
	material.shadow_color = Color("#14090b88")
	material.shadow_size = 22
	collection.add_theme_stylebox_override("panel", material)
	place(collection, "CharacterCollection", Rect2(Vector2(24, 42) / BASE, Vector2(467, 746) / BASE))
	add_art("CollectionFiligree", preload("res://assets/character_select/collection_ginkgo_case.png"), Rect2(24, 42, 467, 746))
	var title := label("角色收藏", Rect2(Vector2(52, 62) / BASE, Vector2(410, 66) / BASE), 42, Color("fff0d7"))
	title.add_theme_font_override("font", COLLECTION_FONT)
	line_between(Vector2(53.0, 151.0) / BASE, Vector2(462.0, 151.0) / BASE, Color("946049"))
	line_between(Vector2(143.0, 176.0) / BASE, Vector2(143.0, 757.0) / BASE, Color("754939"))
	# The collection only lists unlocked characters. The shop owns discovery.
	var tab := small_button("全部", Rect2(Vector2(42, 177) / BASE, Vector2(91, 49) / BASE), scroll_collection_to_top)
	tab.name = "AllCharacters"
	tab.tooltip_text = "全部已拥有角色 · 返回列表顶部"
	tab.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		tab.add_theme_stylebox_override(state, collection_tab_style(state, true))
	tab.add_theme_color_override("font_color", Color("fff0d8"))
	tab.add_theme_color_override("font_pressed_color", Color("fff0d8"))
	var scroll := Motion.WheelList.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	place(scroll, "CharacterScroll", Rect2(Vector2(157, 177) / BASE, Vector2(313, 548) / BASE))
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	var bar := scroll.get_v_scroll_bar()
	var track := collection_style(Color("42282e"), Color.TRANSPARENT, 4, 0)
	track.content_margin_left = 5
	track.content_margin_right = 5
	bar.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, collection_style(Color("d1a479"), Color.TRANSPARENT, 4, 0))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	var group := ButtonGroup.new()
	for index in ROSTER.size():
		var card := Motion.control()
		card.name = "CharacterCard%d" % index
		card.toggle_mode = true
		card.button_group = group
		card.pressed.connect(choose_character.bind(index))
		dress_button(card, true)
		card.custom_minimum_size = Vector2(145, 247)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			card.add_theme_stylebox_override(state, collection_card_style(state))
		grid.add_child(card)
		var art := TextureRect.new()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture = ClubActor.portrait(index)
		place(art, "Portrait", Rect2(0.043, 0.055, 0.914, 0.765), card)
		var caption := Label.new()
		caption.text = ROSTER[index]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.add_theme_font_override("font", COLLECTION_FONT)
		caption.add_theme_font_size_override("font_size", 20)
		caption.add_theme_color_override("font_color", Color("fff0d5"))
		caption.add_theme_color_override("font_shadow_color", Color("#88080a0d"))
		caption.add_theme_constant_override("shadow_offset_y", 2)
		place(caption, "Caption", Rect2(0.06, 0.817, 0.88, 0.095), card)
		var status := Label.new()
		status.name = "Status"
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		status.add_theme_font_size_override("font_size", 12)
		status.add_theme_color_override("font_color", Color("e9c49c"))
		place(status, "Status", Rect2(0.06, 0.916, 0.88, 0.066), card)
		var used := Label.new()
		used.text = "◆ 已选用"
		used.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		used.add_theme_font_size_override("font_size", 13)
		used.add_theme_color_override("font_color", Color("fff0c9"))
		used.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var badge := collection_style(Color("4b222e"), Color("dfab70"), 4, 1)
		badge.shadow_color = Color("#2c09060b")
		badge.shadow_size = 3
		used.add_theme_stylebox_override("normal", badge)
		place(used, "InUse", Rect2(0.49, 0.046, 0.45, 0.101), card)
		var frame := Panel.new()
		var edge := collection_style(Color.TRANSPARENT, Color("ffe2a3"), 5, 3)
		frame.add_theme_stylebox_override("panel", edge)
		place(frame, "PreviewEdge", Rect2(0, 0, 1, 1), card)
		var lip := Panel.new()
		lip.add_theme_stylebox_override("panel", collection_style(Color.TRANSPARENT, Color("bc7540"), 3))
		place(lip, "PreviewInnerEdge", Rect2(0.034, 0.020, 0.932, 0.960), frame)
		var clasp := ColorRect.new()
		clasp.color = Color("fff0c6")
		place(clasp, "PreviewClasp", Rect2(0.39, 0.0, 0.22, 0.014), frame)
		roster_buttons.append(card)
	var roster_count := Label.new()
	roster_count.name = "CollectionCount"
	roster_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	roster_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	roster_count.add_theme_font_override("font", COLLECTION_FONT)
	roster_count.add_theme_font_size_override("font_size", 20)
	roster_count.add_theme_color_override("font_color", Color("fff0d8"))
	place(roster_count, "CollectionCount", Rect2(Vector2(35, 733) / BASE, Vector2(440, 42) / BASE))
	line_between(Vector2(61.0, 728.0) / BASE, Vector2(454.0, 728.0) / BASE, Color("79513f"))
	character_name = collection_label(ROSTER[0], Rect2(560, 107, 340, 83), 60, Color("ffead0"))
	character_name.add_theme_font_override("font", COLLECTION_FONT)
	character_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line_between(Vector2(569.0, 196.0) / BASE, Vector2(808.0, 196.0) / BASE, Color("d5a47a"))
	character_description = collection_label("", Rect2(568, 210, 340, 55), 23, Color("ffe4c8"))
	character_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	motion_name = collection_label("", Rect2(568, 272, 348, 34), 18, Color("e7c5aa"))
	selected_button = small_button("设为当前角色", Rect2(Vector2(568, 320) / BASE, Vector2(250, 58) / BASE), confirm_character)
	selected_button.name = "CharacterSelectedButton"
	selected_button.add_theme_font_size_override("font_size", 21)
	dress_button(selected_button)
	dress_primary_action(selected_button)

func collection_label(value: String, bounds: Rect2, pixels: int, tint: Color) -> Label:
	var node := label(value, Rect2(bounds.position / BASE, bounds.size / BASE), pixels, tint)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return node

func scroll_collection_to_top() -> void:
	var scroll := stage.get_node("CharacterScroll") as Motion.WheelList
	scroll.stop_glide()
	scroll.scroll_vertical = 0

func refresh_collection() -> void:
	var equipped := int(session.selected_character) if session != null else -1
	var owned_count := 0
	for index in roster_buttons.size():
		var card := roster_buttons[index]
		var owned: bool = session != null and index in session.unlocked_characters
		if owned:
			owned_count += 1
		card.visible = owned
		card.get_node("InUse").visible = index == equipped
		card.get_node("PreviewEdge").visible = index == roster_index
		card.get_node("Status").text = "已拥有 · 可选择" if index != equipped else ""
		card.tooltip_text = ROSTER[index] + (" · 已选择" if index == equipped else (" · 已拥有" if owned else " · 未解锁"))
		card.accessibility_name = card.tooltip_text
	var count_label := stage.get_node_or_null("CollectionCount") as Label
	if count_label != null:
		count_label.text = "已珍藏  %d  /  %d 位" % [owned_count, ROSTER.size()]
	update_selection_button()

func choose_character(index: int) -> void:
	index = posmod(index, ROSTER.size())
	if session != null and index not in session.unlocked_characters:
		return
	var changing := roster_index != index
	roster_index = index
	for i in roster_buttons.size():
		roster_buttons[i].set_pressed_no_signal(i == index)
	greeting_time = 0.0
	character_name.text = ROSTER[index]
	character_description.text = CharacterCatalog.DISPLAY_LINES[index]
	if changing:
		Motion.arrive(character_name, Vector2(0, 6))
		Motion.arrive(character_description, Vector2(0, 8))
	var scroll := stage.get_node("CharacterScroll") as ScrollContainer
	(scroll as Motion.WheelList).stop_glide()
	scroll.ensure_control_visible.call_deferred(roster_buttons[index])
	var animated := CharacterCatalog.is_animated(index)
	var inspect := stage.get_node("JadeCharacterChoice") as Button
	inspect.visible = true
	if animated:
		static_role_art.visible = false
		club_actor.visible = true
		club_actor.process_mode = Node.PROCESS_MODE_INHERIT
		club_actor.show_character(index)
		motion_name.text = ClubActor.NAMES[index] + "  ·  点击人物重播"
		inspect.accessibility_name = ROSTER[index] + "，重播动作"
		step_shadow.visible = true
		support_shadow.visible = true
		step_shadow.position = showcase.position + club_actor.foot_contact(0) - step_shadow.size * Vector2(0.5, 0.57)
		support_shadow.position = showcase.position + club_actor.foot_contact(1) - support_shadow.size * Vector2(0.5, 0.57)
	else:
		club_actor.visible = false
		club_actor.process_mode = Node.PROCESS_MODE_DISABLED
		static_role_art.texture = ClubActor.portrait(index)
		static_role_art.visible = true
		motion_name.text = "轻动作 · 点击人物重播"
		inspect.accessibility_name = ROSTER[index] + "，重播动作"
		GuestIdle.update(static_role_art, index, 0.0)
		step_shadow.visible = false
		support_shadow.visible = true
		support_shadow.position = showcase.position + Vector2(showcase.size.x * 0.5, showcase.size.y - 26.0) - support_shadow.size * Vector2(0.5, 0.57)
	refresh_collection()

func confirm_character() -> void:
	if session == null or roster_index not in session.unlocked_characters:
		return
	if int(session.selected_character) == roster_index:
		update_selection_button()
		return
	if not session.select_character(roster_index):
		notice_requested.emit("角色保存失败，请重试")
		update_selection_button()
		return
	update_selection_button()
	play_selection_voice(roster_index)

func play_selection_voice(index: int) -> void:
	if session.muted:
		return
	var path := "res://assets/audio/voice/character_select/select_%d.mp3" % index
	if not ResourceLoader.exists(path):
		return
	if not is_instance_valid(selection_voice):
		selection_voice = AudioStreamPlayer.new()
		selection_voice.volume_db = -5.0
		add_child(selection_voice)
	selection_voice.stop()
	selection_voice.stream = load(path) as AudioStream
	if selection_voice.stream != null:
		selection_voice.play()

func update_selection_button() -> void:
	if not is_instance_valid(selected_button):
		return
	if session == null:
		return
	var selected := session != null and int(session.selected_character) == roster_index
	var owned: bool = roster_index in session.unlocked_characters
	selected_button.text = "已选择" if selected else "设为当前角色"
	selected_button.icon = null
	selected_button.disabled = selected or not owned
	selected_button.tooltip_text = "当前角色" if selected else "选择当前角色"
	selected_button.accessibility_name = selected_button.text + "：" + ROSTER[roster_index]

func acknowledge_selection() -> void:
	greeting_time = 0.0
	if CharacterCatalog.is_animated(roster_index):
		club_actor.pose(idle_time, greeting_time)
	else:
		GuestIdle.update(static_role_art, roster_index, 0.0)

func _process(delta: float) -> void:
	idle_time += delta
	greeting_time += delta
	if CharacterCatalog.is_animated(roster_index):
		club_actor.pose(idle_time, greeting_time)
	else:
		GuestIdle.update(static_role_art, roster_index, greeting_time)

func blink_amount(elapsed: float) -> float:
	return smoothstep(0.0, 0.059, elapsed) * (1.0 - smoothstep(0.073, BLINK_DURATION, elapsed))

func apply_idle_pose(time: float, _closure: float) -> void:
	club_actor.pose(time, greeting_time)

func greeting_weight(time: float) -> float:
	return smoothstep(0.72, 2.02, time) * (1.0 - smoothstep(2.28, 4.18, time))

func advance_action(delta: float) -> void:
	greeting_time += delta
	while greeting_time >= action_duration():
		greeting_time -= action_duration()
		action_index = (action_index + action_rng.randi_range(1, action_count() - 1)) % action_count()

func action_count() -> int:
	return ACTION_DURATIONS.size() if roster_index == 0 else CLIPS[roster_index - 1].size()

func action_duration() -> float:
	return ACTION_DURATIONS[action_index] if roster_index == 0 else CLIPS[roster_index - 1][action_index][1]

func apply_roster_pose(closure: float) -> void:
	var index := roster_index - 1
	var clip: Array = CLIPS[roster_index - 1][action_index]
	var progress := greeting_time / float(clip[1])
	var cycle := fposmod(progress * 2.0, 1.0)
	var inhale_end: float = [0.36, 0.43, 0.32][index]
	var breath := smoothstep(0.0, inhale_end, cycle) * (1.0 - smoothstep(inhale_end, 1.0, cycle))
	var delay: float = [0.21, 0.32, 0.15][index]
	var eyes := smoothstep(delay, delay + 0.08, progress) * (1.0 - smoothstep(0.62, 0.74, progress))
	var head := smoothstep(delay + 0.055, delay + 0.23, progress) * (1.0 - smoothstep(0.67, 0.93, progress))
	var settle := smoothstep(0.27, 0.48, progress) * (1.0 - smoothstep(0.56, 0.77, progress)) - head
	var breath_amount: float = [2.3, 3.1, 2.6][index]
	var rendered_pose := Vector4(breath * breath_amount, head * float(clip[2]), eyes * float(clip[3]), settle * 3.0)
	roster_material.set_shader_parameter("idle_pose", rendered_pose)
	apply_forearm_pose(roster_arm_material, roster_index, rendered_pose, progress)
	roster_material.set_shader_parameter("blink", closure)
	motion_name.text = String(clip[0]) + "  ·  点击人物重播"
	update_contact_shadows(roster_index)

func update_contact_shadows(index: int) -> void:
	var feet: Vector4 = FOOT_CONTACTS[index]
	place_foot_shadow(step_shadow, Vector2(lerpf(512.0, feet.x, 0.75), feet.y))
	place_foot_shadow(support_shadow, Vector2(lerpf(512.0, feet.z, 0.75), feet.w))

func sample_action(index: int, time: float) -> Vector4:
	if index == 0:
		var greeting := greeting_weight(time)
		var shift := smoothstep(0.15, 1.1, time) * (1.0 - smoothstep(2.7, 4.65, time))
		return Vector4(greeting, shift, greeting, greeting)
	var progress := clampf(time / ACTION_DURATIONS[index], 0.0, 1.0)
	var track: Array = ACTIONS[index - 1]
	for segment in range(1, track.size()):
		var next_key: Array = track[segment]
		if progress <= float(next_key[0]):
			var previous: Array = track[segment - 1]
			var first: Vector4 = previous[1]
			return first.lerp(next_key[1], smoothstep(float(previous[0]), float(next_key[0]), progress))
	return Vector4.ZERO

func place_foot_shadow(shadow: TextureRect, foot: Vector2) -> void:
	var world := Vector3((foot.x - 512.0) / 512.0, (1536.0 - foot.y) / 512.0, 0.0)
	var contact := showcase.position + camera.unproject_position(world)
	shadow.position = (contact + Vector2(0.0, 3.0) - shadow.size * 0.5).round()
