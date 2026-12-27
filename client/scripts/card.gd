extends Control

var rank := "5"
var suit := "♠"
const Themes = preload("res://scripts/card_themes.gd")
var theme_override := -1
var face_down := false
var ui_font: Font
const Motion = preload("res://scripts/ui_motion.gd")
var state := {}
const SharedCard = preload("res://scripts/doudizhu_card.gd")
const COURT = preload("res://assets/ui/bj_court_triptych.png")
const PRINT_FONT = preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
const POKER_RATIO := 63.5 / 88.9
# Visible outline of the shared 1028×1530 back art; discard transparent padding.
const BACK_INK := Rect2(19, 22, 990, 1485)
const PIPS := {
	"2":[Vector2(50,28),Vector2(50,112)],
	"3":[Vector2(50,28),Vector2(50,70),Vector2(50,112)],
	"4":[Vector2(32,30),Vector2(68,30),Vector2(32,110),Vector2(68,110)],
	"5":[Vector2(32,30),Vector2(68,30),Vector2(50,70),Vector2(32,110),Vector2(68,110)],
	"6":[Vector2(32,30),Vector2(68,30),Vector2(32,70),Vector2(68,70),Vector2(32,110),Vector2(68,110)],
	"7":[Vector2(32,30),Vector2(68,30),Vector2(50,50),Vector2(32,70),Vector2(68,70),Vector2(32,110),Vector2(68,110)],
	"8":[Vector2(32,30),Vector2(68,30),Vector2(50,50),Vector2(32,70),Vector2(68,70),Vector2(50,90),Vector2(32,110),Vector2(68,110)],
	"9":[Vector2(32,29),Vector2(68,29),Vector2(32,57),Vector2(68,57),Vector2(50,70),Vector2(32,83),Vector2(68,83),Vector2(32,111),Vector2(68,111)],
	"10":[Vector2(32,29),Vector2(68,29),Vector2(50,43),Vector2(32,57),Vector2(68,57),Vector2(32,83),Vector2(68,83),Vector2(50,97),Vector2(32,111),Vector2(68,111)]
}
# Generate once when the table script is warmed, never during the first deal.
static var stock: ImageTexture = SharedCard._make_surface_material(Color("f0ebe0"),20261117,0.008,0.045)

func _ready() -> void:
	resized.connect(queue_redraw)

func _draw() -> void:
	if size.x<=0.0 or size.y<=0.0: return
	var h:=minf(size.y,size.x/POKER_RATIO)
	var w:=h*POKER_RATIO
	var origin:=(size-Vector2(w,h))*0.5
	var factor:=Vector2(w/100.0,h/140.0)
	draw_set_transform(origin,0.0,factor)
	var card_rect:=Rect2(0,0,100,140)
	var theme_id := Themes.for_card(self, theme_override)
	Themes.sync_back_light(self, theme_id if face_down else 0)
	if face_down and theme_id > 0:
		draw_texture_rect(Themes.BACKS[theme_id], card_rect, false)
		return
	if face_down:
		draw_texture_rect_region(SharedCard.BACK_TEXTURE,card_rect,BACK_INK)
		return
	if rank.is_empty() or suit.is_empty(): return
	var edge:=StyleBoxFlat.new()
	edge.bg_color=Color("c9beb0")
	edge.set_corner_radius_all(7)
	draw_style_box(edge,card_rect)
	draw_texture_rect(Themes.FACES[theme_id] if theme_id > 0 else stock, Rect2(0, 0, 100, 138), false)
	var ink:=Color("9f1f2b") if suit in ["♥","♦"] else Color("242021")
	draw_indices(ink)
	draw_set_transform(origin+Vector2(w,h),PI,factor)
	draw_indices(ink)
	draw_set_transform(origin,0.0,factor)
	var court:=["J","Q","K"].find(rank)
	if court>=0:
		var tile_w:=COURT.get_width()/3.0
		var art:=Rect2(20,20,60,100)
		draw_texture_rect_region(COURT,art,Rect2(tile_w*court,0,tile_w,COURT.get_height()))
		draw_rect(art,Color("564d3f"),false,0.9)
	elif rank=="A":
		center_glyph(suit,Vector2(50,70),53 if suit=="♠" else 42,ink)
	else:
		for pip: Vector2 in PIPS.get(rank,[]):
			draw_set_transform(origin+pip*factor,PI if pip.y>70.0 else 0.0,factor)
			center_glyph(suit,Vector2.ZERO,19,ink)

func draw_indices(ink: Color) -> void:
	center_glyph(rank,Vector2(12,17),17 if rank=="10" else 22,ink)
	center_glyph(suit,Vector2(12,36),16,ink)

func center_glyph(value: String, center: Vector2, fs: int, ink: Color) -> void:
	var width:=PRINT_FONT.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	var mid:=(PRINT_FONT.get_ascent(fs)-PRINT_FONT.get_descent(fs))*0.5
	draw_string(PRINT_FONT,center+Vector2(-width*0.5,mid),value,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,ink)

func set_card(value: Dictionary) -> void:
	if value.get("face_down", false) and has_meta("flip"):
		var pending_flip: Tween = get_meta("flip")
		if pending_flip != null and pending_flip.is_valid():
			pending_flip.kill()
		scale.x = 1.0
	state = value.duplicate()
	rank = value.get("rank", "")
	suit = value.get("suit", "")
	face_down = value.get("face_down", false)
	queue_redraw()

func fly_from(origin: Vector2, destination: Vector2, delay: float) -> void:
	pivot_offset = size * 0.5
	position = origin - size * 0.5
	rotation = 0.0
	scale = Vector2.ONE * 0.62
	modulate.a = 0.0
	var flight := Motion.tween(self, "flight")
	flight.tween_interval(delay)
	flight.tween_callback(Motion.sound.bind(self, "deal"))
	flight.tween_property(self, "modulate:a", 1.0, 0.08)
	flight.parallel().tween_property(self, "position", destination, 0.38).set_trans(Tween.TRANS_QUART)
	# Ease the last few pixels of apparent depth into the felt without delaying sound.
	flight.parallel().tween_property(self, "scale", Vector2.ONE * 1.022, .29)
	flight.parallel().tween_property(self, "scale", Vector2.ONE, .09).from(Vector2.ONE * 1.022).set_delay(.29).set_trans(Tween.TRANS_SINE)
	flight.tween_callback(Motion.sound.bind(self, "land"))

func reveal(value: Dictionary) -> void:
	pivot_offset = size * 0.5
	var flip := Motion.tween(self, "flip")
	flip.tween_property(self, "scale:x", 0.025, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	flip.tween_callback(Motion.sound.bind(self, "flip"))
	flip.tween_callback(set_card.bind(value))
	flip.tween_property(self, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_SINE)

func collect(destination: Vector2, delay: float) -> void:
	var flight := Motion.tween(self, "flight")
	flight.tween_interval(delay)
	flight.tween_callback(Motion.sound.bind(self, "collect"))
	flight.tween_property(self, "position", destination, 0.26)
	flight.parallel().tween_property(self, "modulate:a", 0.0, 0.24)
	flight.tween_callback(queue_free)
