extends Control

signal finance_requested
signal activity_requested
signal tasks_requested
signal currency_exchange_requested(kind: String)

const BASE := Vector2(1672, 941)
const Typography = preload("res://scripts/ui_typography.gd")
const Styles = preload("res://scripts/ui_style.gd")
const Motion = preload("res://scripts/ui_motion.gd")
var GOLD: Color = Styles.color("metal")
var CREAM: Color = Styles.color("text")
var font: Font = preload("res://assets/club_ui_font.tres")
var stage: Control
const UI_SCALE := 0.84
# Retain only a small working set of immutable file-backed icons.
const ICON_CACHE_LIMIT := 64
static var button_icon_cache: Dictionary = {}

func compact_ui(parent: Control, exclusions: Array = []) -> void:
	for node in parent.get_children():
		if node.name in exclusions or node.has_meta("ui_rest_scale"):
			continue
		if node is Panel or node is Label or node is Button or node is TextureRect:
			var rest := Vector2(UI_SCALE, UI_SCALE)
			if node.size.x > BASE.x * 0.8:
				rest.x = 1.0
			node.pivot_offset = node.size * 0.5
			node.scale = rest
			node.set_meta("ui_rest_scale", rest)

func place(node: Control, node_name: String, area: Rect2, parent: Control = null) -> void:
	if parent == null:
		parent = stage
	node.name = node_name
	parent.add_child(node)
	node.anchor_left = area.position.x
	node.anchor_top = area.position.y
	node.anchor_right = area.end.x
	node.anchor_bottom = area.end.y
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE

func fit_safe_area() -> void:
	var factor := minf(size.x / BASE.x, size.y / BASE.y)
	stage.scale = Vector2.ONE * factor
	stage.position = (size - BASE * factor) * 0.5
	assert(stage.position.x >= -0.1 and stage.position.y >= -0.1)

func label(value: String, area: Rect2, font_size: int, color: Color = Color(-1, -1, -1)) -> Label:
	if color.r < 0:
		color = CREAM
	var node := Label.new()
	node.text = value
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", Typography.REGULAR if font_size <= 20 else font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.04, 0.025, 0.01, 0.9))
	node.add_theme_constant_override("shadow_offset_y", 2)
	place(node, "Text" + str(stage.get_child_count()), area)
	return node

func panel(area: Rect2, roundness: int = 24, fill: Color = Color(0.035, 0.055, 0.035, 0.88)) -> Panel:
	var node := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	if fill.r < 0.2 and fill.g < 0.2 and fill.b < 0.2:
		style.bg_color = Styles.color("surface")
	style.border_color = GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(roundness)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 5
	node.add_theme_stylebox_override("panel", style)
	place(node, "Frame" + str(stage.get_child_count()), area)
	return node

func line_between(a: Vector2, b: Vector2, color: Color = Color(-1, -1, -1), width: float = 1.3) -> void:
	if color.r < 0:
		color = GOLD
	var line := Line2D.new()
	line.add_point(a * BASE)
	line.add_point(b * BASE)
	line.default_color = color
	line.width = width
	line.antialiased = true
	stage.add_child(line)

func bind_currency_exchange(target: Control, kind: String, node_name: String = "ExchangeCurrency") -> Button:
	var button := hit_area(node_name, Rect2(0, 0, 1, 1), currency_exchange_requested.emit.bind(kind))
	button.reparent(target, false)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "现金换筹码" if kind == "chips" else "钻石换现金"
	button.accessibility_name = button.tooltip_text
	return button

func hit_area(node_name: String, area: Rect2, callback: Callable) -> Button:
	var button := Motion.StableButton.new()
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 0.85, 0.5, 0.08) if state in ["hover", "focus"] else Color(0, 0, 0, 0)
		style.set_corner_radius_all(24)
		button.add_theme_stylebox_override(state, style)
	place(button, node_name, area)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.pressed.connect(callback)
	Motion.bind_button(button)
	return button

func small_button(value: String, area: Rect2, callback: Callable, parent: Control = null) -> Button:
	var button := Motion.StableButton.new()
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.text = value
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_color_override("font_color", CREAM)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("h_separation", 10)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, Styles.compact_button_skin(state))
	button.add_theme_color_override("font_disabled_color", CREAM.lerp(Styles.color("surface"), .35))
	place(button, "Control" + str(stage.get_child_count()), area, parent)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.pressed.connect(callback)
	Motion.bind_button(button)
	return button

# Composite controls share one centered layout and one hover/press transform.
# Native Button signals, focus, hit area and state styling remain on the button.
func button_content(button: Button, caption: String, texture: Texture2D, text_size: int = 23, icon_size: int = 30, vertical: bool = false, tint: bool = true, detail: String = "") -> TextureRect:
	button.text = ""
	button.accessibility_name = caption
	button.set_meta("caption", caption)
	if button.tooltip_text.is_empty():
		button.tooltip_text = caption
	var center := CenterContainer.new()
	center.name = "ButtonContent"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	row.name = "ContentGroup"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 7 if vertical else 10)
	center.add_child(row)
	var icon := TextureRect.new()
	icon.name = "ContentIcon"
	icon.texture = fitted_button_icon(texture)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(icon_size, icon_size)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	if tint:
		Styles.style_icon(icon)
	var text := Label.new()
	text.name = "ContentText"
	text.text = caption
	text.add_theme_font_override("font", font)
	text.add_theme_font_size_override("font_size", text_size)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text_stack := VBoxContainer.new()
	text_stack.name = "TextStack"
	text_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_stack.add_theme_constant_override("separation", 0)
	row.add_child(text_stack)
	text_stack.visible = not caption.is_empty() or not detail.is_empty()
	text_stack.add_child(text)
	if not detail.is_empty():
		var subcaption := Label.new()
		subcaption.name = "ContentDetail"
		subcaption.text = detail
		subcaption.add_theme_font_override("font", font)
		subcaption.add_theme_font_size_override("font_size", 15)
		subcaption.add_theme_color_override("font_color", GOLD)
		subcaption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		subcaption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_stack.add_child(subcaption)
	button.draw.connect(func():
		var state := "font_disabled_color" if button.disabled else ("font_pressed_color" if button.is_pressed() else ("font_hover_color" if button.is_hovered() else "font_color"))
		var ink := button.get_theme_color(state)
		if text.get_theme_color("font_color") != ink:
			text.add_theme_color_override("font_color", ink)
		icon.modulate = Color(0.55, 0.55, 0.55) if button.disabled else Color.WHITE
	)
	return icon

func fitted_button_icon(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var key := texture.get_instance_id()
	if button_icon_cache.has(key):
		return button_icon_cache[key]
	var source := texture.get_image()
	if source == null or source.is_empty():
		return texture
	var bounds := source.get_used_rect()
	var fitted: Texture2D = texture
	if bounds.has_area() and bounds.size != source.get_size():
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = bounds
		fitted = atlas
	if not texture.resource_path.is_empty() and not texture is AtlasTexture:
		if button_icon_cache.size() >= ICON_CACHE_LIMIT:
			button_icon_cache.erase(button_icon_cache.keys()[0])
		button_icon_cache[key] = fitted
	return fitted

func set_button_caption(button: Button, caption: String) -> void:
	if button.has_node("ButtonContent/ContentGroup/TextStack/ContentText"):
		button.get_node("ButtonContent/ContentGroup/TextStack/ContentText").text = caption
		button.set_meta("caption", caption)
		button.accessibility_name = caption
	else:
		button.text = caption

func ui_icon(resource_name: String, node_name: String, area: Rect2, parent: Control = null) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/" + resource_name + ".svg")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(icon, node_name, area, parent)
	Styles.style_icon(icon)
	return icon


func reward_wallet(wallet: Node, kind: String, area: Rect2) -> void:
	var plate := Panel.new()
	place(plate, "CashCapsule" if kind == "cash" else "ChipCapsule", area)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("182f26")
	style.border_color = Color("be9656")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	plate.add_theme_stylebox_override("panel", style)
	currency_icon(kind, "WalletCurrency", Rect2(0.05, 0.12, 0.18, 0.76), plate)
	var amount := label("", Rect2(0.25, 0.06, 0.69, 0.88), 20, Color("ffe4b3"))
	amount.reparent(plate, false)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var refresh := func():
		amount.text = str(wallet.cash_balance if kind == "cash" else wallet.balance)
		amount.add_theme_font_size_override("font_size", 15 if amount.text.length() > 11 else 20)
	wallet.changed.connect(refresh)
	plate.tree_exiting.connect(func():
		if is_instance_valid(wallet) and wallet.changed.is_connected(refresh):
			wallet.changed.disconnect(refresh))
	refresh.call()

func currency_icon(kind: String, node_name: String, area: Rect2, parent: Control = null) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = load("res://assets/ui/currency_" + kind + "_v2.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	place(icon, node_name, area, parent)
	return icon
