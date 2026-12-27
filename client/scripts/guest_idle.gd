extends RefCounted

const SHADER = preload("res://assets/character_select/guest_idle.gdshader")
const Catalog = preload("res://scripts/character_catalog.gd")
const NECKS := [Vector2(0.42, 0.14), Vector2(0.50, 0.15), Vector2(0.51, 0.15)]
const DURATIONS := [6.8, 7.4, 6.3]
const CUES := [Vector3(0.004, -0.0025, -0.033), Vector3(-0.004, -0.001, 0.028), Vector3(0.003, -0.0018, 0.021)]

static func update(art: TextureRect, character_id: int, seconds: float) -> void:
	var index := character_id - Catalog.FIRST_STATIC_ID
	var material := art.material as ShaderMaterial
	if material == null:
		material = ShaderMaterial.new()
		material.shader = SHADER
		art.material = material
	var phase := fposmod(seconds, DURATIONS[index])
	var gesture := smoothstep(0.36, 1.85, phase) * (1.0 - smoothstep(2.65, 4.3, phase))
	var breath := 0.5 - 0.5 * cos(phase * TAU * 2.0 / float(DURATIONS[index]))
	var cue: Vector3 = CUES[index]
	material.set_shader_parameter("drift", Vector2(cue.x * gesture, cue.y * gesture - 0.0016 * breath))
	material.set_shader_parameter("neck", NECKS[index])
	material.set_shader_parameter("tilt", cue.z * gesture)

