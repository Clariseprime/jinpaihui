extends "res://scripts/screen_base.gd"

signal item_requested(index: int)
const LABELS := ["大厅", "角色", "金融", "商城"]
const NAV_ART := [
	preload("res://assets/lobby_games/deco/nav0.png"),
	preload("res://assets/lobby_games/deco/nav1.png"),
	preload("res://assets/lobby_games/deco/nav2.png"),
	preload("res://assets/lobby_games/deco/nav3.png"),
]
const MARK_X := [239.0,635.0,1034.0,1426.0]
var selected_index := 0

func _ready() -> void:
	size = BASE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage = Control.new()
	stage.size = BASE
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	var surface := TextureRect.new()
	surface.name = "CreamCoralNavigationSurface"
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.texture = preload("res://assets/lobby_games/deco/nav.png")
	place(surface, "CreamCoralNavigationSurface", Rect2(20.0 / BASE.x, 842.0 / BASE.y, 1631.0 / BASE.x, 78.0 / BASE.y))
	var edges := [20.0,439.0,836.0,1233.0,1651.0]
	for i in LABELS.size():
		var left: float = edges[i]
		var width: float = edges[i+1] - left
		if i > 0:
			var split := left / BASE.x
			line_between(Vector2(split, 865.0 / BASE.y), Vector2(split, 906.0 / BASE.y), Color("d9a764"), 1.6)
		var navigation := hit_area("Navigation" + str(i), Rect2(left / BASE.x, 842.0 / BASE.y, width / BASE.x, 79.0 / BASE.y), func(): item_requested.emit(i))
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			navigation.add_theme_color_override(key, Color("f0d0a1"))
		navigation.accessibility_name = LABELS[i]
		navigation.set_meta("caption",LABELS[i])
		var icon := TextureRect.new()
		icon.name = "ButtonContent"
		icon.texture = NAV_ART[i]
		icon.position = Vector2([153,557,954,1343][i]-left,[8,7,8,7][i])
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		navigation.add_child(icon)
		Motion.bind_icon_feedback(navigation,icon)
		if i == selected_index:
			var glow := TextureRect.new()
			var fade := GradientTexture2D.new()
			fade.width = 384
			fade.height = 68
			fade.fill = GradientTexture2D.FILL_RADIAL
			fade.fill_from = Vector2(.5,1)
			fade.fill_to = Vector2(1,1)
			fade.gradient = Gradient.new()
			fade.gradient.colors = PackedColorArray([Color("f3953644"),Color("db782100")])
			glow.texture = fade
			glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			glow.position = Vector2(12,5)
			glow.show_behind_parent = true
			navigation.add_child(glow)
			var selected := TextureRect.new()
			selected.texture = preload("res://assets/lobby_games/deco/mark.png")
			selected.mouse_filter = Control.MOUSE_FILTER_IGNORE
			selected.position = Vector2(MARK_X[i]-left-15,61)
			navigation.add_child(selected)
			# Keep the indicator continuous even if a second navigation interrupts it.
			var host := get_viewport()
			var end_x: float = selected.position.x
			var start_x: float = host.get_meta("club_nav_x", MARK_X[i])
			if absf(start_x - MARK_X[i]) > 0.5:
				selected.position.x = start_x-left-15
				glow.position.x += start_x-MARK_X[i]
				var slide := Motion.tween(self, "nav_slide").set_parallel()
				slide.tween_property(selected, "position:x", end_x, .19)
				slide.tween_property(glow, "position:x", 12.0, .19)
				slide.tween_method(func(x: float): host.set_meta("club_nav_x", x), start_x, MARK_X[i], .19)
			else:
				host.set_meta("club_nav_x", MARK_X[i])
		for state in ["normal", "hover", "pressed", "focus"]:
			navigation.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var focus_ring := StyleBoxFlat.new()
		focus_ring.bg_color = Color.TRANSPARENT
		focus_ring.border_color = Color("d7825b")
		focus_ring.set_border_width_all(1)
		focus_ring.set_corner_radius_all(8)
		navigation.add_theme_stylebox_override("focus", focus_ring)
