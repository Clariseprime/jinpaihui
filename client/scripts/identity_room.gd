extends TextureRect

const SceneAtlas = preload("res://assets/identity_club_rooms.png")
var room_atlas: Texture2D = SceneAtlas
var wallet: Node
var base_scene: Texture2D
var foreground_material: ShaderMaterial
var current_tier := -1

func configure(session: Node, original: Texture2D = null, composited_foreground: ShaderMaterial = null) -> void:
	wallet = session
	base_scene = original
	foreground_material = composited_foreground
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(wallet):
		wallet.changed.connect(refresh_identity_scene)
	refresh_identity_scene()

func refresh_identity_scene() -> void:
	var state: Dictionary = wallet.identity_profile if is_instance_valid(wallet) else {}
	var tier := clampi(int(state.get("current", 0)), 0, 3)
	if tier == current_tier:
		return
	current_tier = tier
	if foreground_material != null:
		foreground_material.set_shader_parameter("revealed_environment", tier > 0)
	if tier == 0 and base_scene != null:
		texture = base_scene
		return
	var width := floorf(room_atlas.get_width() * 0.5)
	var height := floorf(room_atlas.get_height() * 0.5)
	var crop := AtlasTexture.new()
	crop.atlas = room_atlas
	crop.region = Rect2((tier % 2) * width + 1, floorf(tier * 0.5) * height + 1, width - 2, height - 2)
	crop.filter_clip = true
	texture = crop