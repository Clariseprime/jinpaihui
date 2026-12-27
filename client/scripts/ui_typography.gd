extends RefCounted

const REGULAR := preload("res://assets/NotoSerifCJKsc-SemiBold.otf")

static func fit_line(label: Label, preferred: int, minimum: int) -> void:
	var font := label.get_theme_font("font")
	var limit := label.size.x - 2.0
	if limit <= 0:
		return
	var pixels := preferred
	while pixels > minimum and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > limit:
		pixels -= 1
	label.add_theme_font_size_override("font_size", pixels)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
