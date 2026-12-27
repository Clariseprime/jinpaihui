extends RefCounted

# Original club artwork. Inset each atlas region to avoid neighbouring texels.
const FINISH = preload("res://assets/atelier/atlas.png")
const OBJECTS = preload("res://assets/atelier/props.png")
const BADGES = preload("res://assets/atelier/badges.png")
const PLAQUE = preload("res://assets/atelier/ruby.png")
const LEATHER = 0
const WALNUT = 1
const PAPER = 2
const MEMBER = 3
const BRASS = 4
const RUBY = 5
const REGIONS = [Rect2(2,2,764,336),Rect2(770,2,764,336),Rect2(2,343,764,334),Rect2(770,343,764,334),Rect2(2,682,764,340),Rect2(770,682,764,340)]

static func sprite(id: int) -> AtlasTexture:
	var tex := AtlasTexture.new()
	if id == RUBY:
		tex.atlas = PLAQUE
		tex.region = Rect2(10,168,2152,380)
		return tex
	tex.atlas = BADGES if id >= 20 else (OBJECTS if id >= 10 else FINISH)
	tex.filter_clip = true
	if id >= 10:
		var cell := tex.atlas.get_size() / 3.0
		var index := id % 10
		tex.region = Rect2(Vector2(index % 3, floori(index / 3.0)) * cell, cell).grow(-2)
		if id == 21: tex.region = Rect2(427,0,398,392)
		if id == 24: tex.region = Rect2(427,395,396,420)
		if id == 23: tex.region = Rect2(4,418,420,398)
		if id == 25: tex.region = Rect2(827,426,413,386)
	else:
		tex.region = REGIONS[id]
	return tex

static func art(parent: Control, id: int, area: Rect2, tint := Color.WHITE) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = sprite(id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if id >= 10 else TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.modulate = tint
	parent.add_child(pic)
	pic.position = area.position
	pic.size = area.size
	return pic

static func skin(b: Button, id: int, quiet := false) -> void:
	var texture := sprite(id)
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var box := StyleBoxTexture.new()
		box.texture = texture
		box.set_texture_margin_all(6)
		if id == RUBY: box.set_texture_margin_all(0)
		box.set_content_margin_all(0)
		if b.icon != null:
			box.content_margin_left = 20
			box.content_margin_right = 14
		box.modulate_color = Color.WHITE
		if quiet:
			box.modulate_color = Color(1,1,1,0.0 if state == "normal" else 0.56)
		elif state == "hover" or state == "hover_pressed":
			box.modulate_color = Color(1.16,1.13,1.09)
		elif state == "pressed":
			box.modulate_color = Color(0.8,0.77,0.74)
		elif state == "disabled":
			box.modulate_color = Color(.56,.55,.54)
		if state == "focus":
			box.draw_center = false
			box.texture = sprite(BRASS)
			box.modulate_color = Color.WHITE
		b.add_theme_stylebox_override(state,box)
	var ink := Color("321b0d") if id == BRASS and not quiet else Color("fff0ce")
	for key in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,ink)
	b.add_theme_color_override("font_disabled_color",Color("dfd2b8"))
	b.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)

static func member(parent: Control, area: Rect2) -> void:
	var card := NinePatchRect.new()
	card.texture = sprite(MEMBER)
	card.patch_margin_left = 54
	card.patch_margin_right = 288
	card.patch_margin_top = 39
	card.patch_margin_bottom = 39
	card.scale = Vector2.ONE * (area.size.y / 334.0)
	card.size = area.size / card.scale
	card.position = area.position
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(card)

static func anchored(parent: Control, id: int, rect: Rect2, tint := Color.WHITE) -> TextureRect:
	var node := art(parent,id,Rect2(),tint)
	node.anchor_left = rect.position.x
	node.anchor_top = rect.position.y
	node.anchor_right = rect.end.x
	node.anchor_bottom = rect.end.y
	return node
