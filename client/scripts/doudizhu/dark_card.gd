extends Button

# 仅暗牌使用。牌角按露出的列宽排版，避免双副牌的 10、JOKER 被邻牌遮挡。
const Cards=preload("res://scripts/doudizhu/cards.gd")
const Themes=preload("res://scripts/card_themes.gd")
const BACK=preload("res://assets/doudizhu/card_back_lake.png")
var card_id:=0
var face_down:=false
var raised:=false
var exposed_width:=80.
var last_card:=false
var compact:=false
static var serif:SystemFont
static var numerals:SystemFont
static var stock:GradientTexture2D

func _ready():
	if not serif:
		serif=SystemFont.new()
		serif.font_names=PackedStringArray(["Times New Roman","Georgia","Noto Serif"])
		serif.font_weight=700
		numerals=SystemFont.new()
		numerals.font_names=serif.font_names
		numerals.font_weight=500
		stock=GradientTexture2D.new()
		stock.width=4
		stock.height=256
		stock.fill_to=Vector2.DOWN
		stock.gradient=Gradient.new()
		stock.gradient.colors=PackedColorArray([Color("ffffff"),Color("e7e6e9")])
	focus_mode=FOCUS_NONE
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus","disabled"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	accessibility_name="暗牌" if face_down else Cards.rank_label(Cards.rank_of(card_id))

func glyph(s:String,box:Rect2,color:Color):
	var fs:=maxi(14,roundi(box.size.y*1.36))
	var face:=numerals if s=="10" else serif
	var width:=face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	var sx:=minf(1.12,box.size.x/maxf(width,1.))
	draw_set_transform(Vector2(box.get_center().x-width*sx*.5,box.position.y+box.size.y*.94),0,Vector2(sx,1))
	if s=="10":draw_string_outline(face,Vector2.ZERO,s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,1,color)
	draw_string(face,Vector2.ZERO,s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color)
	draw_set_transform(Vector2.ZERO)

func _draw():
	var style:=Themes.for_card(self,-1)
	if face_down:
		draw_texture_rect(Themes.BACKS[style] if style>0 else BACK,Rect2(Vector2.ZERO,size),false)
		return
	var h:=size.y
	var edge:=StyleBoxFlat.new()
	edge.set_corner_radius_all(roundi(h*.052))
	edge.bg_color=Color("fefbf5")
	edge.set_border_width_all(1)
	edge.border_color=Color("b4aeaa")
	edge.shadow_size=roundi(h*.031)
	edge.shadow_offset=Vector2(-1,3)
	edge.shadow_color=Color(0,0,0,.35)
	draw_style_box(edge,Rect2(Vector2.ZERO,size))
	if style>0:draw_texture_rect(Themes.FACES[style],Rect2(Vector2.ONE,size-Vector2(2,2)),false)
	else:draw_texture_rect(stock,Rect2(2,h*.05,size.x-4,h*.91),false)
	var rank:=Cards.rank_of(card_id)
	var suit:=Cards.suit_of(card_id)
	var ink:=Color("d61120") if suit in [1,3] or card_id%54==53 else Color("191521")
	var col:=minf(exposed_width,size.x*.45)
	if rank>=16:
		for i in 5:glyph("JOKER"[i],Rect2(2,h*(.05+.15*i),col-4,h*.121),ink)
		if last_card:
			var joker:=preload("res://assets/doudizhu/dark_joker.png")
			draw_texture_rect(joker,Rect2(size.x*.421,h*.105,size.x*.56,h*.78),false,Color.WHITE if rank==16 else Color("ff9595"))
		return
	var symbol:String=["♠","♥","♣","♦"][suit]
	var pad:=1.5 if compact else 4.
	if rank==10:pad=.65 if compact else 2.
	glyph(Cards.rank_label(rank),Rect2(pad,h*.069,col-2.*pad,h*(.298 if compact else .284)),ink)
	glyph(symbol,Rect2(pad,h*(.438 if compact else .405),col-2.*pad,h*(.252 if compact else .22)),ink)
	if last_card and not compact:
		glyph(symbol,Rect2(size.x*.49,h*.647,size.x*.38,h*.231),ink)
