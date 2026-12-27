extends Control

# Real mesh rotors in one fixed-camera 3D world. Only the outer UI remains 2D.
const ORDER := [0,4,1,5,2,6,3,7]
const STEP := TAU/8.0
const RADIUS := 2.85
const WIDTH := 3.58
const SEGMENTS := 128
static var cached_skin: Texture2D
static var cached_mesh: ArrayMesh
static var cached_skin_image: Image
var tease_skin: Texture2D
var reset_skin_at := INF
var swap_skin_at := INF
var skin_reset := false
var skin_swapped := false
var viewport: SubViewport
var viewport_display: TextureRect
var camera: Camera3D
var rotors: Array[Node3D] = []
var skins: Array[StandardMaterial3D] = []
var last_positions := Vector3(INF,INF,INF)
var last_glow := -1.0
var last_suspense := -1.0

func _ready() -> void:
	var build_started := Time.get_ticks_msec()
	viewport = SubViewport.new()
	viewport.name = "ReelWorld3D"
	viewport.size = Vector2i(1114,452)
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var world := Node3D.new()
	world.name = "MechanicalReelAssembly"
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("080b0a")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("fff8ee")
	settings.ambient_light_energy = 0.34
	environment.environment = settings
	world.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-18,-10,0)
	key.light_color = Color("fff8ee")
	key.light_energy = 0.77
	key.shadow_enabled = false
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(25,34,0)
	fill.light_color = Color("bfd2e2")
	fill.light_energy = 0.17
	fill.shadow_enabled = false
	world.add_child(fill)
	camera = Camera3D.new()
	camera.name = "FixedReelCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 18.0
	camera.position = Vector3(0,0,17)
	camera.near = 0.1
	camera.far = 30.0
	world.add_child(camera)
	camera.current = true
	if cached_skin == null:
		cached_skin = make_skin()
	print("SLOT_3D_BUILD skin_ms=",Time.get_ticks_msec()-build_started)
	if cached_mesh == null:
		cached_mesh = make_cylinder()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("bd9855")
	metal.metallic = 0.72
	metal.roughness = 0.27
	for i in 3:
		var rotor := Node3D.new()
		rotor.name = "PhysicalRotor"+str(i)
		rotor.position.x = float(i-1)*3.70
		world.add_child(rotor)
		rotors.append(rotor)
		var material := StandardMaterial3D.new()
		material.albedo_texture = cached_skin
		material.roughness = 0.54
		material.metallic = 0.05
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var drum := MeshInstance3D.new()
		drum.name = "BeveledCylinderMesh"
		drum.mesh = cached_mesh
		drum.material_override = material
		rotor.add_child(drum)
		skins.append(material)
		for side in [-1,1]:
			var cap := MeshInstance3D.new()
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = RADIUS-0.04
			cap_mesh.bottom_radius = RADIUS-0.04
			cap_mesh.height = 0.06
			cap_mesh.radial_segments = 64
			cap.mesh = cap_mesh
			cap.material_override = metal
			cap.rotation.z = PI/2.0
			cap.position.x = float(side)*(WIDTH*0.5+0.015)
			rotor.add_child(cap)
			var rim := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = RADIUS-0.045
			torus.outer_radius = RADIUS+0.02
			torus.rings = 64
			torus.ring_segments = 8
			rim.mesh = torus
			rim.material_override = metal
			rim.rotation.z = PI/2.0
			rim.position.x = float(side)*(WIDTH*0.5+0.015)
			rotor.add_child(rim)
	var view := TextureRect.new()
	viewport_display = view
	view.name = "Live3DViewportTexture"
	view.texture = viewport.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clip := ShaderMaterial.new()
	clip.shader = preload("res://assets/slots/reel_aperture_mask.gdshader")
	view.material = clip
	add_child(view)
	set_motion(Vector3(0,3,5),0.0,0.0)
	print("SLOT_3D_BUILD complete_ms=",Time.get_ticks_msec()-build_started)

static func paint_symbol(strip: Image, face: int, id: int, ordinary: Image, premium: Image) -> void:
	var atlas := premium if id >= 5 else ordinary
	var grid := Vector2i(3, 1) if id >= 5 else Vector2i(4, 2)
	var index := id - 5 if id >= 5 else id
	var cell := atlas.get_size() / grid
	var art := atlas.get_region(Rect2i(Vector2i(index % grid.x, index / grid.x) * cell, cell))
	var size := Vector2i(304 + (id - 5) * 6, 380) if id >= 5 else Vector2i(279, 365)
	art.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	# Drum angle rises in world space while image rows run down.
	art.flip_y()
	strip.blend_rect(art, Rect2i(Vector2i.ZERO, size),
		Vector2i((512 - size.x) / 2, face * 512 + (512 - size.y) / 2))
	strip.fill_rect(Rect2i(0, face * 512, 512, 2), Color("d8c8a7"))

static func make_skin() -> Texture2D:
	var ordinary := preload("res://assets/slots/symbols_gloss_v2.png").get_image()
	var premium := preload("res://assets/slots/symbols_premium_v2.png").get_image()
	ordinary.convert(Image.FORMAT_RGBA8)
	premium.convert(Image.FORMAT_RGBA8)
	var strip := Image.create(512, 4096, false, Image.FORMAT_RGBA8)
	strip.fill(Color("ede4d2"))
	for i in ORDER.size():
		paint_symbol(strip, i, ORDER[i], ordinary, premium)
	cached_skin_image = strip.duplicate()
	strip.generate_mipmaps()
	return ImageTexture.create_from_image(strip)

func prepare_tease(symbol: int, start_phase: float, destination: float) -> void:
	reset_skin_at = start_phase+0.65
	swap_skin_at = destination-2.5
	skin_reset = false
	skin_swapped = false
	tease_skin = null
	if symbol < 0:
		return
	# Only a hidden, non-result face changes. The real target face stays intact.
	var face := posmod(int(round(destination))-1,8)
	var image: Image = cached_skin_image.duplicate()
	image.fill_rect(Rect2i(0,face*512,512,512),Color("ede4d2"))
	var ordinary := preload("res://assets/slots/symbols_gloss_v2.png").get_image()
	var premium := preload("res://assets/slots/symbols_premium_v2.png").get_image()
	ordinary.convert(Image.FORMAT_RGBA8)
	premium.convert(Image.FORMAT_RGBA8)
	paint_symbol(image, face, symbol, ordinary, premium)
	image.generate_mipmaps()
	tease_skin = ImageTexture.create_from_image(image)

static func make_cylinder() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var xs := [-WIDTH/2.0,-WIDTH/2.0+0.045,WIDTH/2.0-0.045,WIDTH/2.0]
	for ring in 4:
		var radius := RADIUS-0.035 if ring in [0,3] else RADIUS
		for j in SEGMENTS+1:
			var theta := TAU*float(j)/float(SEGMENTS)
			vertices.append(Vector3(xs[ring],radius*sin(theta),radius*cos(theta)))
			normals.append(Vector3(0,sin(theta),cos(theta)))
			uv.append(Vector2((float(xs[ring])+WIDTH/2.0)/WIDTH,float(j)/float(SEGMENTS)+0.5/8.0))
	for ring in 3:
		for j in SEGMENTS:
			var a := ring*(SEGMENTS+1)+j
			var b := (ring+1)*(SEGMENTS+1)+j
			indices.append_array(PackedInt32Array([a,b+1,b,a,a+1,b+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func set_motion(positions: Vector3, glow: float, suspense: float) -> void:
	if viewport == null:
		return
	if not skin_reset and positions.z >= reset_skin_at:
		skins[2].albedo_texture = cached_skin
		skin_reset = true
	if not skin_swapped and positions.z >= swap_skin_at:
		if tease_skin != null:
			skins[2].albedo_texture = tease_skin
		skin_swapped = true
	glow = snappedf(glow,0.025)
	suspense = snappedf(suspense,0.04)
	if positions.is_equal_approx(last_positions) and glow == last_glow and suspense == last_suspense:
		return
	for i in 3:
		# Positive X rotation moves the front surface DOWN in camera/screen space.
		rotors[i].rotation.x = fposmod(positions[i],8.0)*STEP
		var amount := glow*0.035+(suspense*0.06 if i == 2 else 0.0)
		skins[i].emission_enabled = amount>0.0
		skins[i].emission = Color("edb05c")*amount
	last_positions = positions
	last_glow = glow
	last_suspense = suspense
	# Frozen rotors reuse their last GPU frame; no continuous offscreen render at rest.
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func validate_geometry() -> void:
	assert(rotors.size() == 3 and cached_mesh.get_surface_count() == 1)
	var arrays := cached_mesh.surface_get_arrays(0)
	var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
	assert(vertex_count == 4*(SEGMENTS+1))
	var before := camera.unproject_position(Vector3(0,0,RADIUS))
	var after := camera.unproject_position(Basis(Vector3.RIGHT,0.05)*Vector3(0,0,RADIUS))
	assert(after.y>before.y)
	print("SLOT_3D geometry=3_rotors vertices_per_drum=",vertex_count," triangles_per_drum=",arrays[Mesh.ARRAY_INDEX].size()/3," camera=perspective front_motion=top_to_bottom direction_delta_y=",after.y-before.y)

func set_render_options(options: Dictionary) -> void:
	if viewport == null:
		return
	var target_size := Vector2i(1114,452)
	var samples: int = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}.get(int(options.get("msaa", 2)), Viewport.MSAA_2X)
	if viewport_display != null:
		viewport_display.material.set_shader_parameter("sharpen", float(options.get("sharpen", 0.0)))
	if viewport.size != target_size or viewport.msaa_3d != samples:
		viewport.size = target_size
		viewport.msaa_3d = samples
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _exit_tree() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if viewport_display != null:
		viewport_display.texture = null
