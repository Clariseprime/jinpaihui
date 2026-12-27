extends Control

var faces: Array = []
var viewport: SubViewport
var world: Node3D
var dice_nodes: Array[Node3D] = []
var displayed: Array = [-1]
static var meshes: Dictionary = {}
const PATTERNS := {
	1:[Vector2(0,0)],2:[Vector2(-1,-1),Vector2(1,1)],
	3:[Vector2(-1,-1),Vector2(0,0),Vector2(1,1)],
	4:[Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)],
	5:[Vector2(-1,-1),Vector2(1,-1),Vector2(0,0),Vector2(-1,1),Vector2(1,1)],
	6:[Vector2(-1,-1),Vector2(1,-1),Vector2(-1,0),Vector2(1,0),Vector2(-1,1),Vector2(1,1)]}

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "DiceWorld3D"
	viewport.size = Vector2i(720,520)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0,0,0,0)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("dae4dc")
	settings.ambient_light_energy = 0.38
	environment.environment = settings
	world.add_child(environment)
	for entry in [[Vector3(-52,-35,0),Color("fff0d2"),0.90],[Vector3(-25,120,0),Color("d9e7ff"),0.22]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = entry[0]
		light.light_color = entry[1]
		light.light_energy = entry[2]
		world.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.8
	camera.position = Vector3(0,6.5,6.5)
	world.add_child(camera)
	camera.look_at(Vector3(0,0.15,0))
	var image := TextureRect.new()
	image.texture = viewport.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.position = Vector2(-180,-147)
	image.size = Vector2(360,260)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	for i in 4:
		var node := Node3D.new()
		node.position = Vector3([-0.77,0.78,-0.81,0.80][i],0.64,[-0.78,-0.72,0.79,0.83][i])
		node.rotation.y = [-0.14,0.17,0.12,-0.18][i]
		world.add_child(node)
		dice_nodes.append(node)
		var shadow := Sprite3D.new()
		shadow.texture = preload("res://assets/dice/cup_shadow.svg")
		shadow.pixel_size = 0.006
		shadow.rotation_degrees.x = -90
		shadow.position = Vector3(node.position.x+0.08,0.015,node.position.z+0.10)
		shadow.modulate = Color(0,0,0,0.65)
		world.add_child(shadow)
	sync_faces()

func _draw() -> void:
	if is_instance_valid(viewport): sync_faces()

func sync_faces() -> void:
	if displayed==faces: return
	displayed = faces.duplicate()
	world.visible = not faces.is_empty()
	for i in 4:
		for child in dice_nodes[i].get_children():
			dice_nodes[i].remove_child(child)
			child.queue_free()
		dice_nodes[i].visible = i<faces.size()
		if i>=faces.size(): continue
		var value := int(faces[i])
		if value not in PATTERNS: continue
		if not meshes.has(value): meshes[value] = rounded_die(value)
		var shape := MeshInstance3D.new()
		shape.mesh = meshes[value]
		dice_nodes[i].add_child(shape)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

# Geometry contains a shallow bowl at each pip, rather than a raised black dot.
static func rounded_die(value: int) -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.30
	material.metallic_specular = 0.38
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	builder.set_material(material)
	var alternatives: Array = [1,2,3,4,5,6].filter(func(v): return v!=value and v!=7-value)
	var front: int = alternatives[0]
	var right: int = alternatives.filter(func(v): return v!=front and v!=7-front)[0]
	var specs := [[Vector3.UP,Vector3.RIGHT,value],[Vector3.DOWN,Vector3.RIGHT,7-value],[Vector3.BACK,Vector3.RIGHT,front],[Vector3.FORWARD,Vector3.LEFT,7-front],[Vector3.RIGHT,Vector3.FORWARD,right],[Vector3.LEFT,Vector3.BACK,7-right]]
	const GRID := 48
	for spec in specs:
		var normal: Vector3 = spec[0]
		var u: Vector3 = spec[1]
		var v := normal.cross(u)
		var points: Array = []
		for pip in PATTERNS[spec[2]]: points.append(pip*0.245)
		for row in GRID:
			for column in GRID:
				for offset in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,1)]:
					var uv := Vector2(float(column+offset.x)/GRID,float(row+offset.y)/GRID)*1.2-Vector2.ONE*0.6
					var flat := normal*0.6+u*uv.x+v*uv.y
					var core := flat.clamp(Vector3.ONE*-0.47,Vector3.ONE*0.47)
					var surface_normal := (flat-core).normalized()
					var vertex := core+surface_normal*0.13
					var ink := Color("eee5d6")
					for pip in points:
						var delta: Vector2 = uv-pip
						var distance := delta.length()
						const RADIUS := 0.094
						if distance<RADIUS:
							vertex -= normal*0.045*(1.0-pow(distance/RADIUS,2))
							surface_normal = (normal-u*delta.x*10.18-v*delta.y*10.18).normalized()
							ink = Color("8d211d") if int(spec[2]) in [1,4] else Color("12221f")
							if distance>RADIUS*0.85: ink = ink.lerp(Color("97846a"),0.38)
					builder.set_color(ink)
					builder.set_normal(surface_normal)
					builder.add_vertex(vertex)
	builder.index()
	return builder.commit()

func set_render_options(options: Dictionary) -> void:
	if is_instance_valid(viewport):
		viewport.msaa_3d = {0:Viewport.MSAA_DISABLED,2:Viewport.MSAA_2X,4:Viewport.MSAA_4X,8:Viewport.MSAA_8X}.get(int(options.get("msaa",4)),Viewport.MSAA_4X)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
