extends Node2D

signal finished
signal payout_requested

const DURATION := 2.35
const GOLD := Color("ffc76a")
const WHITE := Color("fff2bd")
var view: Control
var age := 0.0
var active := false
var tie := false
var paid := false
var anchor := Vector2.ZERO
var card_poses: Array = []
var accents: Array = []
var sound_stage := 0
var font: Font = preload("res://assets/club_ui_font.tres")
var bird: Sprite2D
var room: TextureRect
var room_tone := Color.WHITE
var echoes: Array[Sprite2D] = []

func _ready() -> void:
	bird = Sprite2D.new()
	bird.show_behind_parent = true
	bird.texture = preload("res://assets/effects/bj_phoenix_v1.png")
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
uniform float beat = 0.0;
uniform float split = 0.0;
uniform float flash = 0.0;
uniform vec4 score_safe_rect = vec4(0.0);
varying vec2 stage_position;
void vertex() {
 float wing = smoothstep(0.10, 0.44, abs(UV.x - 0.5)) * (1.0 - smoothstep(0.48, 0.68, UV.y));
 VERTEX.y += sin(beat * 13.0) * wing * 28.0;
 VERTEX.x += sign(UV.x - 0.5) * split * 50.0;
 stage_position = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}
void fragment() {
 vec4 ink = texture(TEXTURE, UV) * COLOR;
 vec2 mirrored_uv = vec2(UV.x > 0.5 ? 1.0 - UV.x : UV.x, UV.y);
 ink = mix(ink, texture(TEXTURE, mirrored_uv) * COLOR, split);
 float wings = smoothstep(0.12, 0.23, abs(UV.x - 0.5)) * (1.0 - smoothstep(0.53, 0.65, UV.y));
 ink.a *= mix(1.0, wings, split);
 ink.rgb = mix(ink.rgb, vec3(1.0, 0.96, 0.72), flash * 0.30);
 vec2 outside = max(score_safe_rect.xy-stage_position,stage_position-score_safe_rect.xy-score_safe_rect.zw);
 ink.a *= smoothstep(0.0,7.0,max(outside.x,outside.y));
 COLOR = ink;
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	bird.material = material
	bird.visible = false
	add_child(bird)
	for i in 3:
		var echo := Sprite2D.new()
		echo.texture = bird.texture
		echo.material = material
		echo.show_behind_parent = true
		echo.visible = false
		add_child(echo)
		echoes.append(echo)

static func natural(cards: Array) -> bool:
	if cards.size() != 2:
		return false
	return (str(cards[0].get("rank", "")) == "A" and str(cards[1].get("rank", "")) in ["10", "J", "Q", "K"]) or (str(cards[1].get("rank", "")) == "A" and str(cards[0].get("rank", "")) in ["10", "J", "Q", "K"])

func begin(is_tie: bool) -> void:
	tie = is_tie
	active = true
	room = view.stage.get_node("Room")
	room_tone = room.modulate
	age = 0
	paid = false
	sound_stage = 0
	anchor = hand_center("player")
	for card in view.cards.player:
		if card.has_meta("flight"):
			var flight: Tween = card.get_meta("flight")
			if flight and flight.is_valid():
				flight.kill()
		var area: Rect2 = card.get_meta("area")
		card_poses.append({"card": card, "position": area.position * view.BASE, "scale": Vector2.ONE, "z": card.z_index})
		card.position = area.position * view.BASE
		card.scale = Vector2.ONE
		card.z_index = 20
	view.action_hold = maxf(view.action_hold, DURATION)
	print("BJ_HIGHLIGHT_START branch=", "tie" if tie else "win", " returned=", view.session.pending_result.get("returned", 0))

func hand_center(seat: String) -> Vector2:
	var hand: Array = view.cards.get(seat, [])
	if hand.is_empty():
		return Vector2.ZERO
	var first: Rect2 = hand[0].get_meta("area")
	var last: Rect2 = hand[-1].get_meta("area")
	return (first.position + last.end) * view.BASE * 0.5

func npc_accent(index: int) -> void:
	accents.append({"position": hand_center("left" if index == 0 else "right"), "age": 0.0})
	view.Motion.sound(self, "bj_npc")
	print("NPC_BJ_FEATHERS seat=", index)

func _process(delta: float) -> void:
	if not active and accents.is_empty() and not bird.visible:
		return
	for accent in accents:
		accent.age += delta
	accents = accents.filter(func(accent): return accent.age < 0.8)
	if active:
		age += delta
		var contraction := sin(clampf(age / 0.65,0,1)*PI)*0.08
		room.modulate = room_tone * Color(1-contraction,1-contraction,1-contraction,1)
		animate_cards()
		if sound_stage == 0:
			sound_stage = 1
			view.Motion.sound(self, "bj_land")
			view.Motion.sound(self, "bj_impact")
		elif sound_stage == 1 and age >= 0.30:
			sound_stage = 2
			view.Motion.sound(self, "bj_charge")
		elif sound_stage == 2 and age >= 0.75:
			sound_stage = 3
			view.Motion.sound(self, "bj_rise_soft" if tie else "bj_rise")
		elif sound_stage == 3 and age >= 1.05:
			sound_stage = 4
			view.Motion.sound(self, "bj_orbit_soft" if tie else "bj_orbit")
		elif sound_stage == 4 and age >= 1.42:
			sound_stage = 5
			view.Motion.sound(self, "bj_balance" if tie else "bj_seal")
		if age >= 1.60 and not paid:
			paid = true
			if not tie:
				view.Motion.sound(self, "bj_stream")
				payout_requested.emit()
		if age >= DURATION:
			restore_cards()
			active = false
			print("BJ_HIGHLIGHT_FINISH duration=", DURATION, " payout=", not tie)
			finished.emit()
	update_bird()
	queue_redraw()

func update_bird() -> void:
	for i in echoes.size():
		var echo := echoes[i]
		echo.visible = active and age >= 1.05 and age < 1.55
		if echo.visible:
			var angle := PI*0.5+(minf(age,1.42)-1.05)/0.37*TAU-(i+1)*0.17
			echo.position = orbit_point(angle)
			var depth := maxf(0,-sin(angle))
			echo.scale = Vector2.ONE * (lerpf(168,58,depth)-i*4) / bird.texture.get_width()
			echo.modulate = Color(1,0.75,0.35,(0.18-i*0.045)*(0.55 if tie else 1.0)*(1.0-smoothstep(1.42,1.55,age)))
	bird.visible = active and age >= 0.75
	if not bird.visible:
		return
	var crest := anchor + Vector2(0,-25)
	var width := 360.0
	var opacity := 1.0 - smoothstep(1.85,2.20,age)
	if tie:
		opacity *= 0.65
	var split := 0.0
	if age < 1.05:
		var rise := smoothstep(0.75,1.05,age)
		bird.position = anchor.lerp(crest,rise)
		width *= 0.5 + rise*0.5
		opacity *= rise
	elif age < 1.42:
		var angle := PI*0.5+(age-1.05)/0.37*TAU
		bird.position = orbit_point(angle)
		width = lerpf(175,60,maxf(0,-sin(angle)))
	else:
		split = smoothstep(1.42,1.60,age)
		bird.position = orbit_point(PI*0.5).lerp(crest,split)
		width = lerpf(175,370,split)
	bird.scale = Vector2.ONE * width / bird.texture.get_width()
	bird.modulate.a = opacity
	bird.material.set_shader_parameter("beat",age)
	bird.material.set_shader_parameter("split",split)
	bird.material.set_shader_parameter("flash",exp(-absf(age-0.79)*35)*0.8)
	var score: Label = view.dealer_score
	var bounds := score.get_global_rect()
	var text_width := score.get_theme_font("font").get_string_size(score.text,HORIZONTAL_ALIGNMENT_LEFT,-1,score.get_theme_font_size("font_size")).x * score.get_global_transform().get_scale().x
	var protected := Rect2(Vector2(bounds.get_center().x-text_width*0.5-8,bounds.position.y-3),Vector2(text_width+16,bounds.size.y+6))
	bird.material.set_shader_parameter("score_safe_rect",Vector4(protected.position.x,protected.position.y,protected.size.x,protected.size.y))

func animate_cards() -> void:
	for i in card_poses.size():
		var pose: Dictionary = card_poses[i]
		if not is_instance_valid(pose.card):
			continue
		var card: Control = pose.card
		var lift := smoothstep(0.30, 0.75, age) * (1.0 - smoothstep(1.95, 2.35, age))
		var impact := sin(clampf(age / 0.30, 0, 1) * PI) * exp(-age * 7.0)
		var spread := clampf(i * 2.0 / maxf(1, card_poses.size() - 1) - 1.0, -1.0, 1.0)
		var last_card := i == card_poses.size() - 1
		card.position = pose.position + Vector2(spread * 10 * lift, -12 * lift + (8 * impact if last_card else 0))
		card.rotation = deg_to_rad(spread * 4.0 * lift)
		card.scale = Vector2.ONE * (1.0 + 0.035 * lift)
		if last_card and age < 0.16:
			var squash := sin(age/0.16*PI)*0.055
			card.scale *= Vector2(1+squash,1-squash)

func restore_cards() -> void:
	if is_instance_valid(room):
		room.modulate = room_tone
	for pose in card_poses:
		if is_instance_valid(pose.card):
			pose.card.position = pose.position
			pose.card.rotation = 0
			pose.card.scale = pose.scale
			pose.card.z_index = pose.z
	card_poses.clear()

func _exit_tree() -> void:
	restore_cards()

func ellipse(angle: float, inset := 0.0) -> Vector2:
	return Vector2(836, 610) + Vector2(cos(angle) * (790 - inset), sin(angle) * (225 - inset * 0.17))

func orbit_point(angle: float) -> Vector2:
	# Keep the entire flying sprite and its echoes below the dealer's arms.
	return Vector2(836,640)+Vector2(cos(angle)*620,sin(angle)*105)

func glow(points: PackedVector2Array, energy: float, width := 2.0) -> void:
	if points.size() < 2 or energy <= 0:
		return
	for layer in [3, 2, 1]:
		draw_polyline(points, Color(GOLD, energy * (0.055 if layer == 3 else 0.15)), width * (layer * 2.8), true)
	draw_polyline(points, Color(GOLD, energy * 0.9), width, true)
	draw_polyline(points, Color(WHITE, energy), maxf(0.7, width * 0.35), true)

func feather(origin: Vector2, tip: Vector2, bend: Vector2, thickness: float, opacity: float) -> void:
	var outline := PackedVector2Array()
	var spine := PackedVector2Array()
	for side in [-1, 1]:
		for j in 17:
			var t := float(j if side == -1 else 16 - j) / 16.0
			var center := (1 - t) * (1 - t) * origin + 2 * (1 - t) * t * bend + t * t * tip
			var tangent := ((bend - origin) * (1 - t) + (tip - bend) * t).normalized()
			outline.append(center + Vector2(-tangent.y, tangent.x) * side * sin(t * PI) * thickness)
			if side == -1:
				spine.append(center)
	var fill := Color("bd681e") * Color(1, 1, 1, opacity * 0.65)
	for j in 16:
		var a := outline[j]
		var b := outline[j+1]
		var c := outline[33-j]
		var d := outline[32-j]
		if b.distance_squared_to(d) > 0.001:
			draw_primitive(PackedVector2Array([a,b,d]),PackedColorArray([fill]),PackedVector2Array())
		if a.distance_squared_to(c) > 0.001:
			draw_primitive(PackedVector2Array([a,d,c]),PackedColorArray([fill]),PackedVector2Array())
	glow(outline, opacity * 0.6, 1.2)
	glow(spine, opacity, 1.6)

func _draw() -> void:
	for accent in accents:
		var opacity: float = sin(accent.age / 0.8 * PI) * 0.8
		for side in [-1, 1]:
			for j in 4:
				feather(accent.position + Vector2(side * 20, 0), accent.position + Vector2(side * (55+j*11), -30-j*9-accent.age*14), accent.position + Vector2(side*50,-40), 2.5, opacity)
	if not active:
		return
	var fade := (1.0 - smoothstep(1.80, 2.35, age)) * (0.55 if tie else 0.85)
	var charge := smoothstep(0, 0.45, age)
	# Table-only shading leaves faces, header, wallet and action bar readable.
	draw_rect(Rect2(45, 389, 1582, 425), Color(0.01, 0.02, 0.025, 0.12 * fade))
	for side in [-1, 1]:
		var rim := PackedVector2Array()
		for i in 97:
			rim.append(ellipse(-1.10 + side * PI * float(i) / 96 * charge))
		glow(rim, fade, 3.4)
	if age < 0.30:
		glow(PackedVector2Array([view.SHOE_EXIT,ellipse(-1.10)]),1.0-age/0.30,2.0)
	var shock := 1.0 - clampf(age / 0.30, 0, 1)
	if shock > 0:
		var points := PackedVector2Array()
		for i in 65:
			var angle := TAU * i / 64
			points.append(anchor + Vector2(cos(angle) * (100 + age*270), sin(angle) * (24 + age*60)))
		glow(points, shock, 2.8)
		for i in 16:
			var a := TAU*i/16.0
			var ray := Vector2(cos(a),sin(a)*0.25)
			glow(PackedVector2Array([anchor+ray*(67+age*140),anchor+ray*(87+age*260)]),shock*0.8,1.2)
	# Deterministic sparks are presentation only and never consume the deck RNG.
	for i in (23 if tie else 46):
		var a := i * 2.39996 + age * (0.16 + (i % 3)*0.09)
		var spark := ellipse(a, 25 + (i % 7)*8)
		spark.y -= sin(age*6+i)*12
		var alpha := fade * (0.3 + 0.7 * pow(absf(sin(i + age*4)), 8))
		draw_line(spark-Vector2(3,0), spark+Vector2(3,0), Color(WHITE,alpha), 1, true)
		draw_line(spark-Vector2(0,3), spark+Vector2(0,3), Color(GOLD,alpha), 1, true)
	if age >= 0.30 and age < 1.60:
		for pose in card_poses:
			if not is_instance_valid(pose.card):
				continue
			var box: Rect2 = pose.card.get_rect().grow(3)
			var edge := PackedVector2Array([box.position, Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y),box.position])
			glow(edge, sin((age-0.3)/1.3*PI)*0.7, 1.6)
			var glint := Vector2(lerpf(box.position.x,box.end.x,fmod((age-0.3)*1.8,1.0)),box.position.y)
			glow(PackedVector2Array([glint-Vector2(7,0),glint+Vector2(7,0)]),fade,2.5)
	if age >= 1.05 and age < 1.42:
		var orbit := (age-1.05)/0.37
		var angle := PI*0.5 + orbit*TAU
		var trail := PackedVector2Array()
		for i in 65:
			trail.append(orbit_point(angle - float(i)/64*1.6))
		glow(trail, fade, 3.2)
		for i in 9:
			var feather_angle := angle-i*0.12
			var point := orbit_point(feather_angle)
			var tangent := Vector2(-sin(feather_angle),cos(feather_angle)*0.30).normalized()
			feather(point-tangent*9,point+tangent*11,point+Vector2(0,-10),2.2,fade*(1.0-i/10.0))
	elif age >= 1.42:
		var seal := smoothstep(1.42, 1.60, age)
		var badge := anchor + Vector2(0,-116)
		var stamp := exp(-maxf(0,age-1.42)*15)*(0.4 if tie else 1.0)
		draw_arc(badge,minf(34,28+(age-1.42)*60),0,TAU,97,Color(WHITE,stamp*0.7),2,true)
		for i in 12:
			var angle := TAU*i/12.0+age*0.5
			var spark := badge+Vector2(cos(angle)*55,sin(angle)*22)*(1+(age-1.42)*0.6)
			draw_line(spark-Vector2(3,0),spark+Vector2(3,0),Color(WHITE,stamp),1.3,true)
		for radius in [48, 44]:
			draw_arc(badge, radius*seal, 0, TAU, 97, Color(GOLD,fade), 2, true)
		var title := "平局" if tie else "21"
		var font_size := 30 if tie else 53
		var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
		for depth in range(5,0,-1):
			draw_string(font,badge+Vector2(-width/2+depth,18+depth),title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(0.33,0.15,0.03,fade))
		draw_string_outline(font,badge+Vector2(-width/2,18),title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,2,Color(GOLD,fade))
		draw_string(font,badge+Vector2(-width/2,18),title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(WHITE,fade))
	if age >= 1.60:
		var flow := clampf((age-1.60)/0.55,0,1)
		for side in [-1,1]:
			var wave := PackedVector2Array()
			for i in 45:
				var t := float(i)/44
				var from := ellipse(PI*0.5 + side*(1-flow)*PI*t)
				var destination: Vector2 = anchor+Vector2(0,-100) if tie else view.live_chips.position+Vector2(110,35)
				wave.append(from.lerp(destination,flow))
			glow(wave,fade*(1-flow),3)
		if not tie and flow < 1:
			var target: Vector2 = view.live_chips.position+Vector2(110,35)
			for j in 3:
				var ribbon := PackedVector2Array()
				for i in 25:
					var t := float(i)/24
					var start := anchor+Vector2((j-1)*48,-22)
					ribbon.append(start.lerp(target,t)+Vector2(sin(t*PI)*(j-1)*15,-sin(t*PI)*26))
				glow(ribbon,fade*sin(flow*PI)*0.6,1.6)
