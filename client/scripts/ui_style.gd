extends RefCounted

static var active_key := "velvet"
static var icon_materials := {}
static var badge_textures := {}
const ORDER := ["velvet", "coral", "cobalt"]
const PROFILES := {
	"velvet": {"name": "翡翠酒红", "surface": "111713", "raised": "202820", "primary": "4c111b", "hover": "661e29", "metal": "d7bc8a", "accent": "dfb174", "text": "f6e8cb", "low": "856644", "mid": "c5a77a", "high": "f3e1ba", "shadow": "392d21"},
	"coral": {"name": "碧海珊瑚", "surface": "10292e", "raised": "193b40", "primary": "873c42", "hover": "9d4b50", "metal": "83ccc1", "accent": "ed9181", "text": "f7edda", "low": "32615f", "mid": "87c7bc", "high": "d7f2e3", "shadow": "163636"},
	"cobalt": {"name": "钴蓝蜜橙", "surface": "142536", "raised": "213b50", "primary": "91471f", "hover": "a85a2d", "metal": "e2bb75", "accent": "83bddd", "text": "fff0d7", "low": "87552e", "mid": "d8ac69", "high": "ffe8bb", "shadow": "38291e"}
}
const ICON_SHADER := "shader_type canvas_item; uniform vec4 low: source_color; uniform vec4 mid: source_color; uniform vec4 high: source_color; uniform vec4 shadow: source_color; varying vec4 vertex_tint; void vertex(){vertex_tint = COLOR;} void fragment(){vec4 p = texture(TEXTURE, UV); vec3 c = p.r < 0.35 ? mix(shadow.rgb,low.rgb,p.r/0.35) : (p.r < 0.7 ? mix(low.rgb,mid.rgb,(p.r-0.35)/0.35) : mix(mid.rgb,high.rgb,(p.r-0.7)/0.3)); COLOR = vec4(c,p.a)*vertex_tint;}"

static func color(role: String) -> Color:
	return Color(PROFILES[active_key][role])

static func select(key: String) -> void:
	active_key = key if PROFILES.has(key) else "velvet"

static func style_icon(icon: TextureRect, key: String = "") -> void:
	if key == "":
		key = active_key
	if not icon_materials.has(key):
		var material := ShaderMaterial.new()
		var shader := Shader.new()
		shader.code = ICON_SHADER
		material.shader = shader
		for role in ["low", "mid", "high", "shadow"]:
			material.set_shader_parameter(role, Color(PROFILES[key][role]))
		icon_materials[key] = material
	icon.material = icon_materials[key]

static func badge_texture() -> Texture2D:
	if not badge_textures.has(active_key):
		var palette: Dictionary = PROFILES[active_key]
		var shape := "M77 3C34 3 3 35 3 77V103C3 130 33 147 77 147S151 130 151 103V77C151 35 120 3 77 3Z"
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="154" height="150" viewBox="0 0 154 150"><path d="%s" fill="#%s" stroke="#%s" stroke-width="3"/><path d="M8 99C8 84 37 86 77 87S146 85 146 99" fill="none" stroke="#%s" stroke-width="1.2"/><path d="M27 24Q77 -8 126 24" fill="none" stroke="#%s" stroke-width="1"/></svg>' % [shape, palette.primary, palette.metal, palette.hover, palette.metal]
		var image := Image.new()
		image.load_svg_from_string(svg, 2.0)
		badge_textures[active_key] = ImageTexture.create_from_image(image)
	return badge_textures[active_key]

static var button_skins: Dictionary = {}

static func button_skin(state: String) -> StyleBox:
	var cache_key := "%s/%s" % [active_key, state]
	if button_skins.has(cache_key):
		return button_skins[cache_key]
	var box: StyleBox
	if state == "focus":
		var focus := StyleBoxFlat.new()
		focus.draw_center = false
		focus.border_color = color("high")
		focus.set_border_width_all(2)
		focus.set_corner_radius_all(12)
		focus.set_content_margin_all(0)
		box = focus
	else:
		var hovered := state == "hover" or state == "hover_pressed"
		var pressed := state == "pressed" or state == "hover_pressed"
		var disabled := state == "disabled"
		var body := color("raised").lightened(.11 if hovered else .035)
		var deep := color("surface").darkened(.17 if pressed else .05)
		var trim := color("metal").darkened(.52 if disabled else (.10 if hovered else .29))
		if pressed:
			body = color("accent").lerp(color("surface"), .74)
		if disabled:
			body = color("surface").lightened(.035)
		var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="112" height="60" viewBox="0 0 112 60">
<defs><linearGradient id="body" x2="0" y2="1"><stop stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>
<rect x="1" y="1" width="110" height="58" rx="12" fill="url(#body)" stroke="#%s" stroke-width="1.5"/>
<rect x="4" y="4" width="104" height="52" rx="9" fill="none" stroke="#%s" stroke-opacity=".30"/>
<path d="M16 5h80" stroke="#%s" stroke-opacity=".35"/>
</svg>""" % [body.to_html(false), deep.to_html(false), trim.to_html(false), trim.to_html(false), color("high").to_html(false)]
		var image := Image.new()
		image.load_svg_from_string(svg)
		var surface := StyleBoxTexture.new()
		surface.texture = ImageTexture.create_from_image(image)
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			surface.set_texture_margin(side, 14)
			surface.set_content_margin(side, 12 if side in [SIDE_LEFT, SIDE_RIGHT] else 4)
		box = surface
	button_skins[cache_key] = box
	return box

static func apply_button_theme(theme: Theme) -> void:
	for kind in ["Button", "OptionButton", "MenuButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			theme.set_stylebox(state, kind, button_skin(state))
		for role in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			theme.set_color(role, kind, color("text"))
		theme.set_color("font_disabled_color", kind, color("text").lerp(color("surface"), .35))
		theme.set_constant("h_separation", kind, 8)


	var popup := StyleBoxFlat.new()
	popup.bg_color = color("surface")
	popup.border_color = color("metal").darkened(.22)
	popup.set_border_width_all(1)
	popup.set_corner_radius_all(9)
	popup.set_content_margin_all(6)
	popup.shadow_color = Color(0, 0, 0, .52)
	popup.shadow_size = 5
	theme.set_stylebox("panel", "PopupMenu", popup)
	var row := StyleBoxFlat.new()
	row.bg_color = color("raised").lightened(.11)
	row.set_corner_radius_all(5)
	theme.set_stylebox("hover", "PopupMenu", row)
	theme.set_color("font_color", "PopupMenu", color("text"))
	theme.set_color("font_hover_color", "PopupMenu", color("high"))
	theme.set_color("font_disabled_color", "PopupMenu", color("text").lerp(color("surface"), .40))
	theme.set_constant("v_separation", "PopupMenu", 8)

static var switch_icons: Dictionary = {}

static func switch_icon(checked: bool, disabled: bool) -> Texture2D:
	var key := "%s/%s/%s" % [active_key, checked, disabled]
	if not switch_icons.has(key):
		var fill := color("raised") if not checked else color("metal").lerp(color("surface"), .55)
		var edge := color("metal").darkened(.45 if disabled else .10)
		var knob := color("high").darkened(.4 if disabled else .0)
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="43" height="23"><rect x="1" y="1" width="41" height="21" rx="10" fill="#%s" stroke="#%s"/><circle cx="%s" cy="11.5" r="7" fill="#%s"/></svg>' % [
			fill.to_html(false), edge.to_html(false), 31 if checked else 12, knob.to_html(false)]
		var image := Image.new()
		image.load_svg_from_string(svg)
		switch_icons[key] = ImageTexture.create_from_image(image)
	return switch_icons[key]
static func compact_button_skin(state: String) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	var focused := state == "focus"
	var disabled := state == "disabled"
	var hovered := state in ["hover", "hover_pressed"]
	var pressed := state in ["pressed", "hover_pressed"]
	surface.bg_color = color("raised").lightened(.10 if hovered else .02)
	if pressed:
		surface.bg_color = color("accent").lerp(color("surface"), .77)
	if disabled:
		surface.bg_color = color("surface").lightened(.02)
	surface.draw_center = not focused
	surface.border_color = color("high") if focused else color("metal").darkened(.52 if disabled else (.13 if hovered else .28))
	surface.set_border_width_all(2 if focused else 1)
	surface.set_corner_radius_all(13)
	surface.border_blend = true
	surface.shadow_size = 0 if focused or disabled or pressed else 3
	surface.shadow_offset = Vector2(0, 2)
	surface.shadow_color = Color(0, 0, 0, .45)
	surface.content_margin_left = 12
	surface.content_margin_right = 12
	surface.content_margin_top = 0
	surface.content_margin_bottom = 0
	return surface

static func use_enamel_action(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var plaque := StyleBoxTexture.new()
		plaque.texture = preload("res://assets/ui/club_enamel_action.svg")
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			plaque.set_texture_margin(side, 20)
			plaque.set_content_margin(side, 4)
		match state:
			"hover": plaque.modulate_color = Color(1.13, 1.08, 1.04)
			"pressed", "hover_pressed": plaque.modulate_color = Color("cfb9ba")
			"disabled": plaque.modulate_color = Color("887c78")
		button.add_theme_stylebox_override(state, plaque)
	button.add_theme_stylebox_override("focus", button_skin("focus"))

