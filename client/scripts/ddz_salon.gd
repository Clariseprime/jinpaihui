extends RefCounted

const Original = preload("res://assets/doudizhu/waterfront_table_v7.png")

static func art(index: int) -> Texture2D:
	if index==0: return Original
	return load("res://assets/doudizhu/salon_%d.png"%index)

static func scenery(index: int) -> Texture2D:
	return load("res://assets/doudizhu/terrace_%d.png"%index)

static func rail_material(felt: int, sample_view := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=preload("res://scripts/ddz_salon.gdshader")
	mat.set_shader_parameter("felt",felt)
	mat.set_shader_parameter("miniature",sample_view)
	mat.set_shader_parameter("rail",preload("res://scripts/ddz_rail.gd").profile(felt))
	return mat

static func apply_layers(wallet: Node, environment: TextureRect, table: TextureRect, felt: int, vista: int) -> void:
	if wallet.changed.is_connected(environment.refresh_identity_scene):
		wallet.changed.disconnect(environment.refresh_identity_scene)
	table.texture=art(felt)
	table.material=rail_material(felt)
	environment.material=null
	if vista==0:
		environment.current_tier=-1
		environment.configure(wallet,scenery(0))
	else:
		environment.texture=scenery(vista)
		var live := ShaderMaterial.new()
		live.shader=preload("res://scripts/ddz_vista.gdshader")
		live.set_shader_parameter("vista",vista)
		environment.material=live
