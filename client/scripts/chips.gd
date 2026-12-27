extends Control

const PALETTE := {100: Color("b13121"), 500: Color("205d9a"), 1000: Color("ba8733"), 5000: Color("328975"), 10000: Color("585189"), 25000: Color("50515e"), 50000: Color("bc842d")}
const Styles = preload("res://scripts/ui_style.gd")
var colors: Array[Color] = [PALETTE[100]]
var counts: Array[int] = [1]
var tray := false
var amount := 0
var denominations: Array = [100,500,1000]
const IVORY := Color("eddfbf")

func set_amount(value: int) -> void:
	amount = maxi(0, value)
	var remaining := amount
	colors.clear()
	counts.clear()
	for index in range(denominations.size()-1,-1,-1):
		var denomination: int=denominations[index]
		var count := int(remaining / denomination)
		remaining %= denomination
		if count > 0:
			colors.append(PALETTE[denomination])
			counts.append(mini(count, 10))
	# Neutral stake marker for an all-in remainder; it has no selectable denomination.
	if remaining > 0:
		colors.append(IVORY.darkened(0.22))
		counts.append(1)
	tooltip_text = "本局下注：%s 筹码" % amount
	queue_redraw()

func _make_custom_tooltip(for_text: String) -> Object:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Styles.color("surface")
	style.border_color = Styles.color("metal")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	frame.add_theme_stylebox_override("panel", style)
	var caption := Label.new()
	caption.text = for_text
	caption.add_theme_font_override("font", preload("res://assets/club_ui_font.tres"))
	caption.add_theme_font_size_override("font_size", 21)
	caption.add_theme_color_override("font_color", Styles.color("text"))
	frame.add_child(caption)
	return frame

func _draw() -> void:
	if tray:
		var center := Vector2(23 + maxi(0, colors.size() - 1) * 17.5, 31)
		var radius := 62.0 if colors.size() <= 1 else 66.0
		draw_set_transform(center, 0, Vector2(1, 0.28))
		draw_circle(Vector2(0, 6), radius + 1, Color("2b1a10"), true, -1, true)
		draw_circle(Vector2.ZERO, radius, Color("c5a36c"), true, -1, true)
		draw_circle(Vector2(0, -1), radius - 3, Color("57391e"), true, -1, true)
		draw_arc(Vector2.ZERO, radius - 1, 0, PI, 64, Color("eed7a9"), 2, true)
		draw_set_transform(Vector2.ZERO)
	for stack_index in colors.size():
		var center := Vector2(stack_index * 35 + 22, 28)
		draw_set_transform(center + Vector2(2, 8), 0, Vector2(1, 0.42))
		draw_circle(Vector2.ZERO, 26, Color(0, 0, 0, 0.28), true, -1, true)
		draw_set_transform(Vector2.ZERO)
		for level in counts[stack_index]:
			draw_chip(center - Vector2(0, level * 6 + 4), colors[stack_index], level == counts[stack_index] - 1, level * 0.19)

func ellipse_point(angle: float, y_offset: float = 0.0, radius: float = 25.0) -> Vector2:
	return Vector2(cos(angle) * radius, sin(angle) * radius * 0.42 + y_offset)

func draw_chip(center: Vector2, pigment: Color, top_chip: bool, rotation: float) -> void:
	var body := PackedVector2Array()
	for i in 33:
		body.append(center + ellipse_point(PI * i / 32.0))
	for i in range(32, -1, -1):
		body.append(center + ellipse_point(PI * i / 32.0, 6))
	draw_colored_polygon(body, pigment.darkened(0.32))
	for stripe in range(1, 8, 2):
		var angle := fmod(stripe * PI / 8.0 + rotation, PI - 0.16) + 0.08
		var insert := PackedVector2Array([center + ellipse_point(angle - 0.06, 0.8), center + ellipse_point(angle + 0.06, 0.8), center + ellipse_point(angle + 0.06, 5), center + ellipse_point(angle - 0.06, 5)])
		draw_colored_polygon(insert, IVORY.darkened(0.27))
	var lower_edge := PackedVector2Array()
	for i in 33:
		lower_edge.append(center + ellipse_point(PI * i / 32.0, 6))
	draw_polyline(lower_edge, pigment.darkened(0.52), 1.2, true)
	var bevel:=PackedVector2Array()
	for j in 19: bevel.append(center+ellipse_point(PI*float(j)/32.0,3.8))
	draw_polyline(bevel,pigment.lightened(0.22),0.85,true)
	draw_set_transform(center, 0, Vector2(1, 0.42))
	draw_circle(Vector2.ZERO, 25, pigment.darkened(0.45), true, -1, true)
	draw_circle(Vector2(0, -1), 24, pigment, true, -1, true)
	for stripe in 8:
		var angle := stripe * TAU / 8.0 + rotation
		var insert := PackedVector2Array([Vector2(cos(angle - 0.09), sin(angle - 0.09)) * 24 + Vector2(0,-1), Vector2(cos(angle + 0.09), sin(angle + 0.09)) * 24 + Vector2(0,-1), Vector2(cos(angle + 0.09), sin(angle + 0.09)) * 18 + Vector2(0,-1), Vector2(cos(angle - 0.09), sin(angle - 0.09)) * 18 + Vector2(0,-1)])
		draw_colored_polygon(insert, IVORY)
	if top_chip:
		draw_arc(Vector2(0,-1),23.0,3.45,5.10,36,Color(1.0,.88,.62,.58),1.1,true)
		draw_circle(Vector2(0, -1), 16.5, pigment.darkened(0.12), true, -1, true)
		draw_arc(Vector2(0,-1), 17, 0, TAU, 64, Color("d7bd88"), 1, true)
		draw_polyline(PackedVector2Array([Vector2(0,-10),Vector2(9,-1),Vector2(0,8),Vector2(-9,-1),Vector2(0,-10)]), Color("d7bd88"), 1, true)
	draw_set_transform(Vector2.ZERO)
