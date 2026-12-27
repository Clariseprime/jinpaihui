extends TextureRect

const Profile = preload("res://scripts/player_profile.gd")
const PORTRAIT_SHADER = preload("res://assets/ui/avatar_portrait.gdshader")
# Each retained portrait has an individual palette and engraved backdrop.
const DESIGNS := {
	1: ["绯绒花窗", "341824", "985968", "ead0a4"],
	2: ["午夜星扇", "122535", "3e6f90", "c5d5df"],
	3: ["香槟织锦", "49382a", "aa8f65", "f3dfb6"],
	4: ["苍松月轮", "1d3331", "587c6e", "d9c28e"],
	5: ["翡翠拱廊", "103b36", "469782", "ead4a8"],
	6: ["琥珀折扇", "3c2519", "b08042", "f0d29b"],
	7: ["孔雀织影", "14353e", "478e9b", "e7c88a"],
	9: ["石榴金环", "3c1824", "a65463", "edbd87"],
	11: ["铜玫窗影", "422624", "ac7064", "f1cba0"],
	13: ["紫晶羽扇", "2c2142", "817099", "e4c9d6"],
	15: ["月白锦纹", "35444a", "94a9aa", "e1e1d7"],
	17: ["青竹月弧", "163529", "5b9772", "d7cf9e"],
	19: ["蓝金穹顶", "142b45", "4d78ad", "e6c485"]
}

func configure(id: int, chosen: bool = false) -> void:
	if id not in DESIGNS:
		id = 1
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture = load(Profile.avatar_path(id))
	var info: Array = DESIGNS[id]
	var ink := ShaderMaterial.new()
	ink.shader = PORTRAIT_SHADER
	ink.set_shader_parameter("ground", Color(info[1]))
	ink.set_shader_parameter("light_color", Color(info[2]))
	ink.set_shader_parameter("metal", Color(info[3]))
	ink.set_shader_parameter("design", float(Profile.AVATAR_IDS.find(id)))
	ink.set_shader_parameter("selected", 1.0 if chosen else 0.0)
	material = ink
