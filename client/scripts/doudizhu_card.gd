extends Button

const Cards = preload("res://scripts/doudizhu/cards.gd")
const BACK_TEXTURE = preload("res://assets/doudizhu/card_back_lake.png")
var card_id := 0
var raised := false
var pending := false
var preview_lift:=0.0:
	set(value):
		preview_lift=value
		queue_redraw()
var preview_tween:Tween

func preview(host,height:float,delay:=0.) -> void:
	if preview_tween and preview_tween.is_valid(): preview_tween.kill()
	if is_equal_approx(height,preview_lift): return
	preview_tween=create_tween()
	host.track_motion(preview_tween)
	preview_tween.tween_property(self,"preview_lift",height,.077).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
const Themes = preload("res://scripts/card_themes.gd")
var theme_override := -1
var face_down := false
var font: Font = preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
var landlord := false
var exposed_width := 140.0
var compact := false
var single_card := false
static var face_font_cache: Font
static var paper_material_cache: ImageTexture

func _ready() -> void:
	if face_font_cache==null:
		var face_font := SystemFont.new()
		face_font.font_names = PackedStringArray(["Times New Roman", "Georgia"])
		face_font.font_weight = 700
		face_font_cache=face_font
	if paper_material_cache==null:
		paper_material_cache=_make_surface_material(Color("ece8df"),20261117,0.008,0.055)
	font = face_font_cache
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rank := Cards.rank_of(card_id)
	if face_down: accessibility_name="暗牌"
	elif rank==17: accessibility_name="BIG JOKER"
	elif rank==16: accessibility_name="SMALL JOKER"
	else: accessibility_name=Cards.rank_label(rank)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func _draw() -> void:
	var theme_id := Themes.for_card(self, theme_override)
	Themes.sync_back_light(self, theme_id if face_down else 0)
	if face_down:
		draw_texture_rect(Themes.BACKS[theme_id] if theme_id > 0 else BACK_TEXTURE,Rect2(Vector2.ZERO,size),false)
		return
	var offset:=Vector2(0,-preview_lift)
	draw_set_transform(offset)
	var fanned:=exposed_width<size.x-1.0
	var small_single:=single_card or size.y<=70.0
	var face_rect:=Rect2(Vector2.ZERO,size)
	if small_single:
		face_rect=Rect2(Vector2.ZERO,size)
	else:
		var side:=StyleBoxFlat.new()
		side.bg_color=Color("d7d1c5")
		side.set_corner_radius_all(9)
		side.corner_detail=10
		var height:=1. if raised else clampf(preview_lift/16.,0.,.75)
		side.shadow_color=Color(.035,.024,.056,.12+.15*height)
		side.shadow_size=3+roundi(6.*height)
		side.shadow_offset=Vector2(0,2.+5.*height)
		draw_style_box(side,Rect2(Vector2(0,2),Vector2(size.x,size.y-2)))
		face_rect=Rect2(Vector2(1,0),Vector2(maxf(1,size.x-3),maxf(1,size.y-3)))
	draw_texture_rect(Themes.FACES[theme_id] if theme_id > 0 else paper_material_cache, face_rect, false)
	var rank := Cards.rank_of(card_id)
	var suit := Cards.suit_of(card_id)
	var red := suit in [1, 3] or card_id % 54 == 53
	var ink := Color("d92530") if red else Color("201b2b")
	var point := Cards.rank_label(rank)
	var fs := int(size.y * (0.49 if size.y<100 else 0.265))
	if point.length()>1 and size.y>=100: fs=int(size.y*0.235)
	if compact: fs=int(size.y*0.40)
	if exposed_width < 47 and size.y>=100: fs = mini(fs, int(exposed_width*.88))
	if rank >= 16:
		var small_card:=size.y<100
		var joker_size:=13 if small_card else mini(int(exposed_width*.78),maxi(8,int(size.y*0.18)))
		var joker_start_y:=size.y*(0.18 if small_card else 0.23)
		var joker_step:=float(joker_size)*(0.84 if small_card else 0.90)
		var joker_letters:Array[String]=["J","O","K","E","R"]
		for i in joker_letters.size():
			var letter: String=joker_letters[i]
			var letter_width:=font.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,joker_size).x
			var letter_scale:=1.18
			var letter_x:=(minf(exposed_width,size.x)-letter_width*letter_scale)*0.5
			draw_set_transform(offset+Vector2(letter_x,0),0,Vector2(letter_scale,1))
			draw_string(font,Vector2(0,joker_start_y+i*joker_step),letter,HORIZONTAL_ALIGNMENT_LEFT,-1,joker_size,ink)
			draw_set_transform(offset)
	else:
		var width := font.get_string_size(point,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var squeeze := clampf((exposed_width-(7 if compact else 14))/maxf(1,width),0.55,1.0)
		draw_set_transform(offset+Vector2(3 if exposed_width<47 else (6 if compact else 10),0),0,Vector2(squeeze,1))
		draw_string(font, Vector2(0, fs+7), point, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		draw_set_transform(offset)
	var symbol: String = ["♠", "♥", "♣", "♦"][clampi(suit, 0, 3)] if rank < 16 else "★"
	var symbol_size := int(size.y*(0.37 if compact else (0.24 if size.y<100 else 0.19)))
	if exposed_width < 47: symbol_size = mini(symbol_size,int(exposed_width*.82))
	if rank < 16:
		draw_string(font, Vector2(3 if exposed_width<47 else (7 if compact else 12), fs+symbol_size+7), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, symbol_size, ink)
	# Match the reference: overlapping cards show only their corner index; a full card gets one large suit mark.
	if rank < 16 and not fanned and size.x > 80:
		_draw_card_pip(symbol,Vector2(size.x*0.72,size.y*0.76),int(size.y*0.37),ink)
	if pending:
		var shade := StyleBoxFlat.new()
		shade.bg_color = Color(0.24,0.19,0.39,0.28)
		shade.set_corner_radius_all(8)
		draw_style_box(shade,face_rect)

func _draw_card_pip(symbol: String, center: Vector2, pip_size: int, ink: Color) -> void:
	var width:=font.get_string_size(symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,pip_size).x
	draw_string(font,Vector2(center.x-width*0.5,center.y+pip_size*0.34),symbol,HORIZONTAL_ALIGNMENT_LEFT,-1,pip_size,ink)

static func _make_surface_material(base: Color, seed_value: int, grain_amount: float, light_amount: float) -> ImageTexture:
	const WIDTH:=256
	const HEIGHT:=384
	const RADIUS:=24.0
	var image:=Image.create(WIDTH,HEIGHT,false,Image.FORMAT_RGBA8)
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	for y in HEIGHT:
		for x in WIDTH:
			var offset:=Vector2(x,y)-Vector2(WIDTH-1,HEIGHT-1)*0.5
			var edge:=offset.abs()-(Vector2(WIDTH-1,HEIGHT-1)*0.5-Vector2.ONE*RADIUS)
			var inset:=RADIUS-edge.max(Vector2.ZERO).length()-minf(maxf(edge.x,edge.y),0.0)
			var coverage:=clampf(inset+0.5,0.0,1.0)
			var light:=light_amount*(1.0-float(y)/HEIGHT)+light_amount*0.4*(1.0-float(x)/WIDTH)
			var grain:=rng.randf_range(-grain_amount,grain_amount)
			var bevel:=1.0-smoothstep(0.0,5.0,inset)
			var edge_light:=lerpf(0.095,-0.07,clampf(0.52+offset.y/HEIGHT+offset.x/WIDTH*0.3,0.0,1.0))
			var value:=1.0+light+grain+bevel*edge_light
			image.set_pixel(x,y,Color(base.r*value,base.g*value,base.b*value,coverage))
	return ImageTexture.create_from_image(image)
