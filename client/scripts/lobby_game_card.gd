extends Button

const Motion = preload("res://scripts/ui_motion.gd")
const FONT = preload("res://assets/club_ui_font.tres")
const ART := [
	preload("res://assets/lobby_games/deco/blackjack_compact.png"),
	preload("res://assets/lobby_games/deco/slots.png"),
	preload("res://assets/lobby_games/deco/more.png"),
	preload("res://assets/lobby_games/deco/cup.png"),
	preload("res://assets/lobby_games/deco/landlord_feature.png"),
	preload("res://assets/lobby_games/deco/highlow.png")
]
# Local title artwork includes the embossed lettering and chevron.
const TYPE := [Rect2(188,49,170,73),Rect2(188,74,144,50),Rect2(156,64,157,45),Rect2(337,36,225,62),Rect2(52,390,258,80),Rect2(151,56,158,58)]
var caption := ""
var entry_index := 0
var allow_sheen := false
var status_label: Label
var title: TextureRect
var picture: TextureRect
var mask: BitMap
static var masks: Dictionary = {}
static var material_shader: Shader
var pointer := Vector2(.5,.5)
var target_pointer := Vector2(.5,.5)
var intensity := 0.0
var pressure := 0.0
var pointer_inside := false
var keyboard_focus := false
var entered_from := 0.0

func _ready() -> void:
	accessibility_name = caption
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var art: Texture2D = ART[entry_index]
	if not masks.has(entry_index):
		var hit := BitMap.new()
		hit.create_from_image_alpha(art.get_image(),.35)
		masks[entry_index] = hit
	mask = masks[entry_index]
	picture = TextureRect.new()
	picture.name = "GameIcon" + str(entry_index)
	picture.texture = art
	picture.size = size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	var region: Rect2 = TYPE[entry_index]
	if material_shader == null:
		material_shader = Shader.new()
		material_shader.code = """shader_type canvas_item;
	uniform vec4 lettering;
	uniform bool shine;
	uniform vec2 touch_uv = vec2(.5);
	uniform float touch_strength = 0.0;
	void fragment(){
		vec2 p = UV / TEXTURE_PIXEL_SIZE;
		if(all(greaterThanEqual(p,lettering.xy)) && all(lessThan(p,lettering.zw))) discard;
		if (touch_strength > .001 && COLOR.a > .02) {
			vec2 q = (UV - touch_uv) * vec2(2.7, 2.15);
			float glint = exp(-dot(q,q)*2.4);
			COLOR.rgb += vec3(.17,.125,.064)*glint*touch_strength*COLOR.a;
		}
		if(shine && COLOR.b > COLOR.g * 1.35 && COLOR.r > COLOR.g && COLOR.a > .98){
			float d = (p.x + p.y * .32 - (mod(TIME,6.0)*320.0-90.0))/68.0;
			float falloff = 1.0 - smoothstep(372.,403.,p.y);
			COLOR.rgb += vec3(.105,.10,.06)*exp(-d*d)*falloff;
		}
	}"""
	var face := ShaderMaterial.new()
	face.shader = material_shader
	face.set_shader_parameter("lettering",Vector4(region.position.x,region.position.y,region.end.x,region.end.y))
	face.set_shader_parameter("shine",entry_index == 4 and allow_sheen)
	picture.material = face
	var wordmark := AtlasTexture.new()
	wordmark.atlas = art
	wordmark.region = region
	wordmark.filter_clip = true
	title = TextureRect.new()
	title.name = "GameTitle"
	title.texture = wordmark
	title.position = region.position
	title.size = region.size
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	status_label = Label.new()
	status_label.name = "GameStatus"
	status_label.position = Vector2(24, 104)
	status_label.size = Vector2(size.x - 48, 24)
	if entry_index == 0:
		status_label.position = Vector2(180,124)
		status_label.size = Vector2(170,30)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_override("font", FONT)
	status_label.add_theme_font_size_override("font_size", 20)
	status_label.add_theme_constant_override("outline_size",4)
	status_label.add_theme_color_override("font_outline_color",Color("08291e"))
	status_label.add_theme_color_override("font_color",Color("fff2b3"))
	status_label.add_theme_color_override("font_shadow_color",Color.BLACK)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(status_label)
	update_status_layout()
	set_meta("ui_rest_scale", Vector2.ONE)
	set_meta("hover_scale", 1.0)
	set_meta("press_scale", 1.0)
	Motion.bind_button(self)
	for layer in [picture, title, status_label]:
		layer.pivot_offset = size * .5 - layer.position
		layer.set_meta("art_origin", layer.position)
	mouse_entered.connect(func():
		pointer_inside = true
		set_process(true))
	mouse_exited.connect(func():
		pointer_inside = false
		keyboard_focus = false
		set_process(true))
	focus_entered.connect(func():
		keyboard_focus = not pointer_inside
		set_process(true))
	focus_exited.connect(func():
		keyboard_focus = false
		set_process(true))
	button_down.connect(func(): set_process(true))
	button_up.connect(func(): set_process(true))
	set_process(false)

func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	return mask != null and mask.get_bitv(Vector2i(point))

func update_status_layout() -> void:
	status_label.visible = not status_label.text.is_empty()

# Transform the art and lettering about the same pivot. The alpha mask and
# physical button never move, even when two neighbouring entries overlap.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventScreenTouch:
		pointer_inside = _has_point(event.position)
		target_pointer = (event.position / size).clamp(Vector2.ZERO, Vector2.ONE)
		if event is InputEventScreenTouch and not event.pressed: pointer_inside = false
		set_process(true)

func enter_from(direction: int) -> void:
	entered_from = direction * 10.0
	set_process(true)

func _process(delta: float) -> void:
	var held: bool = get_meta("ui_down", false)
	var on := not disabled and (keyboard_focus or (pointer_inside and (held or not OS.has_feature("mobile"))))
	var press := on and held
	var goal := 1.0 if on else 0.0
	var depth := 1.0 if press else 0.0
	var follow := 1.0 - exp(-delta * 35.0)
	pointer = pointer.lerp(target_pointer if pointer_inside else Vector2(.5,.5), follow)
	intensity = lerpf(intensity, goal, follow)
	pressure = lerpf(pressure, depth, 1.0-exp(-delta*(60.0 if press else 34.0)))
	entered_from = lerpf(entered_from, 0.0, follow)
	if absf(intensity-goal) < .003 and absf(pressure-depth) < .003 and absf(entered_from) < .04 and (not on or pointer.distance_to(target_pointer) < .003 or not pointer_inside):
		intensity = goal
		pressure = depth
		entered_from = 0.0
		set_process(false)
	var lift := intensity * (1.0-pressure)
	var offset := Vector2(entered_from, 2.0*pressure-4.0*lift)
	var lean := (pointer.x-.5)*lift
	var zoom := 1.0 + .017*lift - .03*pressure
	for layer in [picture,title,status_label]:
		var origin: Vector2 = layer.get_meta("art_origin")
		layer.position = origin + offset
		layer.rotation = lean * .026
		layer.scale = Vector2.ONE * zoom
	var face := picture.material as ShaderMaterial
	face.set_shader_parameter("touch_uv",pointer)
	face.set_shader_parameter("touch_strength",intensity if allow_sheen else 0.0)
	modulate = Color.WHITE.lerp(Color(1.075,1.06,1.025),lift).lerp(Color(.86,.82,.79),pressure)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		pointer_inside = false
		keyboard_focus = false
		set_meta("ui_down", false)
		set_process(true)
