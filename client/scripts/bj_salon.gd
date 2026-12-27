extends RefCounted

const CAST := preload("res://assets/ui/bj_seated_cast.png")
const SEATS_A := preload("res://assets/ui/bj_nocturne_a.png")
const SEATS_B := preload("res://assets/ui/bj_nocturne_b.png")
const PLATES := preload("res://assets/ui/bj_salon_plates.png")
const SERIF := preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
enum { RUBY, WALNUT, FELT, CASH, PAPER, JADE }

static func region(sheet: Texture2D, rect: Rect2) -> AtlasTexture:
	return preload("res://scripts/ui_atlas.gd").tile(sheet, rect)

static func card_shoe() -> AtlasTexture:
	return region(CAST, Rect2(1152,512,384,500))

static func seat(index: int) -> AtlasTexture:
	# Only these seven portraits have matching seated artwork.
	if index < 0 or index >= 7:
		return null
	var sheet := SEATS_A if index < 4 else SEATS_B
	var side := sheet.get_width() / 2
	return region(sheet, Rect2(index % 2 * side, (index % 4) / 2 * side, side, side))

static func plaque(id: int, tint := Color.WHITE) -> StyleBoxTexture:
	var panel := StyleBoxTexture.new()
	var row := id / 2
	panel.texture = region(PLATES, Rect2(776 if id%2 else 14, [146,419,698][row], 748, [199,199,191][row]))
	panel.modulate_color = tint
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		panel.set_content_margin(side, 0)
	return panel

static func dress(button: Button, id: int) -> void:
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal","hover","pressed","disabled","hover_pressed"]:
		var tint: Color = {"hover":Color(1.24,1.21,1.16),"pressed":Color(.77,.74,.72),"disabled":Color(.51,.53,.55)}.get(state,Color.WHITE)
		button.add_theme_stylebox_override(state, plaque(id, tint))
	button.add_theme_font_override("font", SERIF)
	button.add_theme_color_override("font_shadow_color",Color("240e08"))
	button.add_theme_constant_override("shadow_offset_y",2)

static func seated_player(stage: Control, index: int) -> void:
	var portrait := TextureRect.new()
	portrait.name = "SeatedPlayer"
	portrait.texture = seat(index)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.size = Vector2(356,356)
	portrait.position = Vector2(-32,461)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# The chair falls into shadow below the rail. Keep the fingertips fully lit.
	var edge := ShaderMaterial.new()
	edge.shader = preload("res://assets/ui/salon_seat_edge.gdshader")
	portrait.material = edge
	stage.add_child(portrait)
