extends MeshInstance2D

const A = preload("res://assets/cast_nocturne/trioA.png")
const B = preload("res://assets/cast_nocturne/trioB.png")
const SOLO = preload("res://assets/cast_nocturne/role1.png")
const RIG = preload("res://assets/cast_nocturne/ensemble.gdshader")
const NAMES := ["翻掌相邀","轻整衣领","挥手问候","侧首示意","托起星仪","提琴致意","捧香颔首"]
const DURATIONS := [7.4, 8.1, 6.7, 7.8, 8.6, 7.1, 8.3]
const REGIONS := [Vector4(0,0,512,1024),Vector4(0,0,1024,1536),Vector4(512,0,512,1024),Vector4(1024,0,512,1024),Vector4(0,0,590,1024),Vector4(590,0,434,1024),Vector4(1024,0,512,1024)]
const EYES := [Vector4(310,83,345,92),Vector4(301,104,337,89),Vector4(249,108,289,94),Vector4(203,100,237,89),Vector4(298,115,333,102),Vector4(162,119,201,106),Vector4(190,116,227,102)]
const NECK := [Vector2(303,151),Vector2(347,157),Vector2(278,164),Vector2(242,155),Vector2(335,171),Vector2(195,175),Vector2(224,174)]
const JOINT := [Vector4(232,343,0,0),Vector4(235,331,132,181),Vector4(185,200,0,0),Vector4(349,350,0,0),Vector4(237,334,0,0),Vector4(345,511,0,0),Vector4(274,409,62,145)]
const FEET := [Vector4(245,998,395,1010),Vector4(269,1004,459,1011),Vector4(137,1001,406,1007),Vector4(78,1009,397,1004),Vector4(295,1006,402,1004),Vector4(160,1000,304,1005),Vector4(209,1002,294,1006)]
const GESTURES := [Vector4(.14,0,0,-5),Vector4(-.052,0,-3,-7),Vector4(-.18,0,0,0),Vector4(0,0,0,0),Vector4(.054,0,-5,-4),Vector4(.057,0,-7,-5),Vector4(.016,0,-6,4)]
const SHIFT := [Vector2(-7,3),Vector2(6,1),Vector2(-8,2),Vector2(10,-3),Vector2(-4,-2),Vector2(5,4),Vector2(-4,5)]
static var shared_mesh: ArrayMesh
static var wave_mesh: ArrayMesh
var character_index := 0
var rig: ShaderMaterial

static func source(index: int) -> Texture2D:
	return SOLO if index == 1 else (A if index < 4 else B)

static func portrait(index: int, shop := false) -> Texture2D:
	var art := AtlasTexture.new()
	art.atlas = source(index)
	var region: Vector4 = REGIONS[index]
	var eyes: Vector4 = EYES[index]
	var extent := 170.0 if shop else 192.0
	art.region = Rect2(region.x + ((eyes.x + eyes.z - extent) * 0.5) * region.w / 1024.0, 0, extent * region.w / 1024.0, 240 * region.w / 1024.0)
	art.filter_clip = true
	return art

static func make_mesh(wave := false) -> ArrayMesh:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var faces := PackedInt32Array()
	const COLS := 64
	const ROWS := 96
	for y in range(ROWS + 1):
		for x in range(COLS + 1):
			# Extra vertices around the raised hand and hair, keeping the same vertex budget.
			var u := float(x) / COLS
			var v := float(y) / ROWS
			var px := 158.0 * u / .19 if u < .19 else (158.0 + 82.0 * (u-.19) / .39 if u < .58 else 240.0 + 272.0 * (u-.58) / .42)
			var py := 72.0 * v / .09 if v < .09 else (72.0 + 90.0 * (v-.09) / .39 if v < .48 else 162.0 + 606.0 * (v-.48) / .52)
			var point := Vector2(px, py) if wave else Vector2(x * 512.0 / COLS, y * 768.0 / ROWS)
			points.append(point)
			uvs.append(point / Vector2(512, 768))
	for y in ROWS:
		for x in COLS:
			var i := y * (COLS + 1) + x
			faces.append_array(PackedInt32Array([i, i + 1, i + COLS + 1, i + 1, i + COLS + 2, i + COLS + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = faces
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

func _ready() -> void:
	if shared_mesh == null:
		shared_mesh = make_mesh()
	mesh = shared_mesh
	rig = ShaderMaterial.new()
	rig.shader = RIG
	material = rig
	show_character(character_index)

func show_character(index: int) -> void:
	character_index = index
	if rig == null:
		return
	if index == 2 and wave_mesh == null:
		wave_mesh = make_mesh(true)
	mesh = wave_mesh if index == 2 else shared_mesh
	texture = source(index)
	rig.set_shader_parameter("region", REGIONS[index])
	rig.set_shader_parameter("source_size", texture.get_size())
	rig.set_shader_parameter("role", index)
	rig.set_shader_parameter("neck", NECK[index])
	rig.set_shader_parameter("eyes", EYES[index])
	rig.set_shader_parameter("joint", JOINT[index])
	pose(0.0, 0.0)

func fit(bounds: Vector2) -> void:
	var factor := minf(bounds.x / 512.0, bounds.y / 768.0)
	scale = Vector2.ONE * factor
	position = Vector2((bounds.x - 512.0 * factor) * 0.5, bounds.y - 768.0 * factor)

func foot_contact(index: int) -> Vector2:
	var feet: Vector4 = FEET[character_index]
	var region: Vector4 = REGIONS[character_index]
	var point := Vector2(feet.x,feet.y) if index == 0 else Vector2(feet.z,feet.w)
	return position + (Vector2(256.0 - region.z * 384.0 / region.w,0) + point * .75) * scale

static func beat(t: float, start: float, peak: float, hold: float, end: float) -> float:
	return smoothstep(start,peak,t) * (1.0 - smoothstep(hold,end,t))

func pose(idle_time: float, action_time: float) -> void:
	var i := character_index
	var t := fposmod(action_time, DURATIONS[i])
	var lead: float = [.32,.61,.21,.72,.47,.56,.35][i]
	var shift := beat(t,lead,lead+1.12,2.35,3.96)
	var tilt := beat(t,lead+.14,lead+.91,1.97,3.14)
	var reach := beat(t,lead+.22,lead+1.06,2.23,3.64)
	if i == 2:
		reach -= .94*beat(t,1.21,1.52,1.57,1.96)
		reach -= .89*beat(t,2.04,2.35,2.41,2.84)
	# Slightly vary breath length without resetting the phase at gesture loops.
	var breathing_time := idle_time + .095 * sin(idle_time * .76 + i) - .095 * sin(float(i))
	var breath := beat(fposmod(breathing_time,3.72+i*.13),0,1.38,1.57,3.62+i*.13)
	var blink := beat(t-lead,.18,.251,.289,.425)+beat(t,DURATIONS[i]-.95,DURATIONS[i]-.88,DURATIONS[i]-.84,DURATIONS[i]-.69)
	var gesture: Vector4 = GESTURES[i] * reach
	gesture.w = GESTURES[i].w * (beat(t,lead+.6,lead+1.56,2.56,4.32)-.19*beat(t,4.29,4.63,4.69,5.39))
	rig.set_shader_parameter("closure",blink)
	rig.set_shader_parameter("body_offset",SHIFT[i]*shift+Vector2(0,-2.45*breath))
	rig.set_shader_parameter("head_angle",float([.073,-.065,.067,-.092,.056,-.064,.077][i])*tilt)
	rig.set_shader_parameter("arm_angles",gesture)

