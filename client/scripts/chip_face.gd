extends Sprite2D

const FACE_FONT = preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
var front: Label
var back: Label
var denomination := 0
var showing_front := true

func configure(art: Texture2D, value: int, gold_face: bool) -> void:
	texture = art
	denomination = value
	for side in 2:
		var number := Label.new()
		number.name = "FrontDenomination" if side == 0 else "BackDenomination"
		number.text = str(value)
		number.position = Vector2(-100, -54)
		number.size = Vector2(200, 76)
		number.pivot_offset = number.size * 0.5
		number.scale.y = 1.15 if side == 0 else -1.15
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.add_theme_font_override("font", FACE_FONT)
		var pixels := mini(58, maxi(18, int(340.0 / maxf(1, number.text.length()))))
		number.add_theme_font_size_override("font_size", pixels)
		number.add_theme_color_override("font_color", Color("342510") if gold_face else Color("fff1cd"))
		number.add_theme_color_override("font_shadow_color", Color(1.0, 0.9, 0.65, 0.25) if gold_face else Color(0.1, 0.04, 0.02, 0.75))
		number.add_theme_constant_override("shadow_offset_y", 2)
		add_child(number)
		if side == 0: front = number
		else: back = number
	set_front_visible(true)

func set_front_visible(is_front: bool) -> void:
	showing_front = is_front
	front.visible = is_front
	back.visible = not is_front
