extends RefCounted
const PRICE := 648
const NAMES := ["经典", "翡翠回纹", "绯红花玺", "星海罗盘"]
const NOTES := ["原版牌面与牌背", "墨绿织纹 · 玉章牌角", "酒红金纹 · 花玺牌角", "午夜蓝 · 星芒牌角"]
static var BACKS := [null, clean_print(preload("res://assets/shop/deck_jade_back.png")), clean_print(preload("res://assets/shop/deck_ruby_back.png")), clean_print(preload("res://assets/shop/deck_night_back.png"))]
static var FACES := [null, clean_print(preload("res://assets/shop/deck_jade_face.png")), clean_print(preload("res://assets/shop/deck_ruby_face.png")), clean_print(preload("res://assets/shop/deck_night_face.png"))]

# Skip the original magenta matte and its antialiased fringe at every draw scale.
static func clean_print(source: Texture2D) -> AtlasTexture:
	var print_area := AtlasTexture.new()
	print_area.atlas = source
	print_area.region = Rect2(Vector2.ZERO, source.get_size()).grow(-2)
	print_area.filter_clip = true
	return print_area

static func for_card(node: CanvasItem, override_id: int) -> int:
	if override_id >= 0:
		return override_id
	var wallet := node.get_tree().get_first_node_in_group("card_theme_wallet")
	return int(wallet.card_theme) if is_instance_valid(wallet) else 0


const BACK_LIGHT := preload("res://assets/shop/deck_back_light.gdshader")
const LIGHT_TONES := [Color.WHITE, Color("c9f1a9"), Color("ff9b83"), Color("a8d7ff")]
static var light_materials: Dictionary = {}

static func back_light(theme_id: int, quality: String) -> ShaderMaterial:
	if theme_id <= 0:
		return null
	var animate := quality != "low"
	var key := theme_id * 2 + int(animate)
	if not light_materials.has(key):
		var light := ShaderMaterial.new()
		light.shader = BACK_LIGHT
		light.set_shader_parameter("light_tint", LIGHT_TONES[theme_id])
		light.set_shader_parameter("phase_offset", float(theme_id - 1) * 1.6)
		light.set_shader_parameter("breathing", animate)
		light_materials[key] = light
	return light_materials[key]

static func sync_back_light(node: CanvasItem, theme_id: int) -> void:
	var wallet := node.get_tree().get_first_node_in_group("card_theme_wallet") if theme_id > 0 else null
	var quality: String = wallet.graphics_quality if is_instance_valid(wallet) else "high"
	var light := back_light(theme_id, quality)
	if node.material != light:
		node.material = light
