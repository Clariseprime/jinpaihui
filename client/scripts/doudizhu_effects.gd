extends Control

signal sound(key: String, db: float)
const IMPACT = preload("res://assets/doudizhu/impact_fx.png")
const DETONATE := .45
const IGNITE := .20
var shaking := false

const Cards = preload("res://scripts/doudizhu/cards.gd")
const FONT = preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
const ART = preload("res://assets/doudizhu/combo_art.png")
const TITLES = {"triple":"三张","triple_single":"三带一","triple_pair":"三带二",
	"four_two_single":"四带二","four_two_pair":"四带两对","triple_chain":"飞机",
	"airplane_single":"飞机带单","airplane_pair":"飞机带对","straight":"顺子",
	"pair_chain":"连对","spring":"春天","anti_spring":"反春","bomb":"炸弹","rocket":"王炸"}
const SEATS = [Vector2(888,507),Vector2(646,319),Vector2(1124,319)]
var model: Node
var active: Array[Dictionary] = []
var sprites: Array[AtlasTexture] = []
var paper := StyleBoxFlat.new()

func _ready() -> void:
	name = "ComboEffects"
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(1672,941)
	z_index = 90
	for region in [Rect2(0,0,627,555),Rect2(636,60,615,473),Rect2(0,585,633,602),Rect2(650,549,604,624)]:
		var sprite := AtlasTexture.new()
		sprite.atlas = ART
		sprite.region = region
		sprite.filter_clip = true
		sprites.append(sprite)
	for region in [Rect2(60,0,565,595),Rect2(774,0,332,590),Rect2(0,630,630,620),Rect2(640,617,614,637)]:
		var sprite := AtlasTexture.new()
		sprite.atlas = IMPACT
		sprite.region = region
		sprite.filter_clip = true
		sprites.append(sprite)
	paper.bg_color=Color("fff4d8")
	paper.border_color=Color("ad7434")
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(5)
	clear()

func clear() -> void:
	_camera(Vector2.ZERO)
	active.clear()
	set_process(false)
	queue_redraw()

func play(move: Dictionary, seat: int, delay := 0.0) -> void:
	var kind: String=move.pattern
	var count: int=move.get("cards",[]).size()
	var title: String=TITLES.get(kind,"")
	var family := "small"
	if kind in ["spring","anti_spring"]: family="win"
	elif kind in ["bomb","rocket"]:
		family="blast"
		if kind=="rocket" and count==4: title="四王炸"
		elif count>4: title=str(count)+" 张炸弹"
	elif kind in ["straight","pair_chain"]: family="run"
	elif kind in ["triple_chain","airplane_single","airplane_pair"]: family="flight"
	var duration := 1.55 if family=="win" else (1.12 if family!="small" else (.34 if title=="" else .66))
	if active.size()>=3: active.pop_front()
	if family=="blast":
		duration=1.32
		if kind=="bomb": sound.emit("fuse",-10.0)
	for prev in active:
		if delay==0 and family!="small" and prev.family not in ["small","blast"]: prev.age=maxf(prev.age,prev.duration*.88)
	active.append({"family":family,"kind":kind,"title":title,"count":count,"age":-delay,
		"duration":duration,"seat":seat,"rank":move.get("main_rank",0),"span":move.get("chain_length",1)})
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	if model.paused:
		_camera(Vector2.ZERO)
		return
	var kick := Vector2.ZERO
	for i in range(active.size()-1,-1,-1):
		var cue := active[i]
		var before: float=cue.age
		cue.age+=delta
		if cue.family=="blast":
			var rocket: bool=cue.kind=="rocket"
			var impact := IGNITE if rocket else DETONATE
			var elapsed: float=cue.age-impact
			if before<impact and elapsed>=0:
				sound.emit("lift" if rocket else "blast",-6.0 if rocket else -4.0)
			if not rocket and cue.age>=.34 and elapsed<0:
				kick.y+=4.0*sin((cue.age-.34)*55.0)
			if elapsed>=0 and elapsed<.55:
				var force := 7.0+float(cue.count)*.65
				if rocket: force=(6.0 if cue.count==4 else 4.0)*(1.0+elapsed*3)
				kick+=Vector2(sin(131*elapsed),cos(97*elapsed))*force*pow(1-elapsed/.55,2)
		if active[i].age>=active[i].duration: active.remove_at(i)
	_camera(kick.limit_length(13))
	if active.is_empty(): set_process(false)
	queue_redraw()

# Only the renderer moves. Preserve the stage's layout and input transform.
func _camera(offset: Vector2) -> void:
	if offset.is_zero_approx() and not shaking: return
	var stage := get_parent() as Control
	var xf := stage.get_transform()
	if not offset.is_zero_approx():
		var zoom := 1.0+offset.length()*.0024
		xf=xf*Transform2D(0.0,Vector2.ONE*zoom,0.0,offset+stage.size*.5*(1-zoom))
	RenderingServer.canvas_item_set_transform(stage.get_canvas_item(),xf)
	shaking=not offset.is_zero_approx()

func sprite_at(index: int, pos: Vector2, width: float, angle: float, alpha: float) -> void:
	var tex := sprites[index]
	var extent := tex.get_size()*width/tex.get_width()
	draw_set_transform(pos,angle)
	draw_texture_rect(tex,Rect2(-extent*.5,extent),false,Color(Color.WHITE,alpha))
	draw_set_transform(Vector2.ZERO)

func caption(title: String, pos: Vector2, pt: int, tint: Color, alpha: float) -> void:
	var at := pos+Vector2(-FONT.get_string_size(title,0,-1,pt).x*.5,pt*.34)
	draw_string_outline(FONT,at+Vector2(0,4),title,0,-1,pt,12,Color("25132c",alpha))
	draw_string_outline(FONT,at,title,0,-1,pt,6,Color(tint.darkened(.51),alpha))
	draw_string(FONT,at,title,0,-1,pt,Color("fff5cb",alpha))

func _draw() -> void:
	for cue in active:
		if cue.age<0: continue
		if cue.family=="blast":
			if cue.kind=="rocket": _launch(cue)
			else: _throw(cue)
			continue
		var t: float=cue.age/cue.duration
		var a := smoothstep(0,.085,t)*(1-smoothstep(.69,1,t))
		var pop := 1.0-pow(1-minf(1,t*5),3)+.13*sin(t*PI*5)*maxf(0,1-t*2)
		var center := Vector2(836,264)
		var tint := Color("ff982c")
		var width := 180.0
		var pt := 55
		match cue.family:
			"small":
				center=SEATS[cue.seat]+Vector2(0,-48-t*36)
				width=64 if cue.title=="" else 108
				pt=33
				a*=.48 if cue.title=="" else .95
			"win":
				center.y=123
				tint=Color("66ebff") if cue.kind=="anti_spring" else Color("ffcf46")
				width=212
			"flight","run":
				tint=Color("5be6ff") if cue.kind!="pair_chain" else Color("dc95ff")
				width=154
		var origin := center+Vector2(0,12*(1-pop)-18*t)
		sprite_at(3,origin,width*(1.22+.62*t)*pop,t*.8,a*.72)
		var burst: bool=cue.family=="win"
		var radius := width*(.16+.84*(1-pow(1-t,3)))
		for i in (44 if burst else 14):
			var dir := Vector2.from_angle(i*2.4)
			var p := origin+dir*radius*(.65+fmod(i*.39,.61))*Vector2(1.42,.72)
			if cue.family=="win": p.y+=140*t*t
			var tail := dir*(5+(i%6)*4)*(1-t)
			draw_line(p-tail,p,Color(tint,a*.55),4,true)
			draw_line(p-tail*.5,p,Color("fff5cf",a),2,true)
		if burst:
			for i in 3:
				var angle := 2.094*i+t*2.7
				draw_arc(origin,radius*.82,angle,angle+1.64,36,Color(tint,a*(1-t)),5,true)
			sprite_at(2,origin,width*pop,(1-pop)*-.52,a)
		elif cue.family=="flight":
			var x := (t-.5)*920+1780*pow(absf(t-.5),2)*signf(t-.5)
			var plane := origin+Vector2(x,-x*.145)
			for i in [-1,0,1]:
				var point := plane+Vector2(-68,18*i)
				draw_line(point+Vector2(-247,36),point,Color(tint,a*.4),9,true)
				draw_line(point+Vector2(-247,36),point,Color("fffbe1",a*.94),3,true)
				if i!=0: sprite_at(1,point+Vector2(-122,40*i),82,-.1,a*.94)
			sprite_at(1,plane,217,-.12+sin(t*TAU)*.14,a)
		elif cue.family=="run":
			for i in cue.span:
				var turn: float = (i-(cue.span-1)*.5)*.098
				var spread := smoothstep(i*.024,.23+i*.024,t)*a
				if spread==0: continue
				var pos := origin+Vector2(turn*399,turn*turn*135-21)*spread
				for j in (2 if cue.kind=="pair_chain" else 1):
					draw_set_transform(pos+Vector2(j*9,j*18),turn*spread,Vector2.ONE*spread)
					draw_style_box(paper,Rect2(-24,-36,48,72))
					draw_string(FONT,Vector2(-19,-5),Cards.rank_label(cue.rank-cue.span+1+i),0,-1,25,Color("b82c31") if (i+j)%2 else Color("241c34"))
			draw_set_transform(Vector2.ZERO)
		if cue.title!="":
			var label_pos := origin+Vector2(0,0 if cue.family=="small" else 62)
			caption(cue.title,label_pos,maxi(1,roundi(pt*pop)),tint,a)

func _shock(pos: Vector2, time: float, power: float) -> void:
	var t := clampf(time/.62,0,1)
	var radius := power*(1-pow(1-t,3))
	draw_set_transform(pos,0,Vector2(1,.22))
	for i in 2:
		draw_arc(Vector2.ZERO,radius*(1-i*.18),0,TAU,96,Color("ffce67",pow(1-t,2)),(9-i*5)*(1-t)+.5,true)
	draw_set_transform(Vector2.ZERO)
	for i in 56:
		var v := Vector2.from_angle(i*2.4)
		v.y=-absf(v.y)*.87
		var p := pos+v*radius*(.34+fmod(i*.37,.66))+Vector2.DOWN*34*t*t
		var trail := v*(9+i%10*4)*(1-t)
		draw_line(p-trail,p,Color("ff6212",1-t),4,true)
		draw_line(p-trail*.59,p,Color("fff6b0",1-t),2,true)

func _throw(cue: Dictionary) -> void:
	var age: float=cue.age
	var force := 1.0+.051*(int(cue.count)-4)
	var ground := Vector2(836,529)
	if age<DETONATE:
		var u := minf(1,age/.34)
		var start: Vector2=[Vector2(239,673),Vector2(478,373),Vector2(1317,373)][cue.seat]
		var floor_pos := start.lerp(ground,u)
		var height := 710*u*(1-u)+18*sin(PI*maxf(0,age-.34)/.11)
		var w := (110+70*u+40*sin(PI*u))*force
		var spin := (u-1)*4.25*(-1 if cue.seat==2 else 1)
		var center := floor_pos-Vector2(0,height+w*.36)
		draw_set_transform(floor_pos,0,Vector2(1,.19))
		for j in 6: draw_circle(Vector2.ZERO,w*(.19+.045*j),Color(0,0,0,.11*(1-height/225)))
		draw_set_transform(Vector2.ZERO)
		sprite_at(4,center-Vector2(-.06,.14).rotated(spin)*w,w,spin,smoothstep(0,.045,age))
		var wick := center+Vector2(.40,-.50).rotated(spin)*w
		for i in 9:
			var d := Vector2.from_angle(2.4*i+age*12)
			draw_line(wick+d*6,wick+d*(17+10*sin(i+age*61)),Color("ffdd69"),2,true)
		return
	var time := age-DETONATE
	var a := 1-smoothstep(.32,.84,time)
	var width := (90+217*(1-exp(-time*19))+61*time)*force
	var center := ground-Vector2(0,width*.41+time*64)
	_shock(ground,time,354*force)
	sprite_at(6,center,width,time*.23,a)
	sprite_at(3,center,width*1.28,time,.94*exp(-time*11))
	caption(cue.title,ground-Vector2(0,48+time*43),roundi(57+13*exp(-time*12)),Color("fa5622"),smoothstep(.04,.14,time)*a)

func _launch(cue: Dictionary) -> void:
	var age: float=cue.age
	var quad: bool=cue.count==4
	var elapsed := maxf(0,age-IGNITE)
	var burn := smoothstep(0,.16,elapsed)
	var flight := maxf(0,elapsed-.07)
	# Let the rocket recede toward the horizon below the counter.
	var rise := minf(386,1680*flight*flight)
	var depth := clampf(1-rise/416,0,1)
	var foot := Vector2(836,516-rise)
	var w := (154 if quad else 131)*smoothstep(0,.14,age)*depth
	var distance_fade := smoothstep(.08,.31,depth)
	var alpha := 1-smoothstep(.52,1.07,elapsed)
	if elapsed>0:
		_shock(Vector2(836,519),elapsed,310 if quad else 230)
		for side in [-1,1]:
			var drift := Vector2(side*(50+elapsed*172),509-elapsed*45)
			var tex := sprites[7]
			var size := Vector2(219,66)*burn
			draw_texture_rect_region(tex,Rect2(Vector2(836,0)+drift-size*.5,size),Rect2(0,469,614,168),Color(Color.WHITE,alpha*.76))
		var length := minf(405,36+rise*.98)*burn*(1+.045*sin(96*age))
		var extent := Vector2(minf(158,length*.92)*sqrt(depth),length)
		draw_texture_rect(sprites[7],Rect2(foot-Vector2(extent.x*.5,13),extent),false,Color(Color.WHITE,alpha*distance_fade))
		sprite_at(3,foot,w*.48,age,burn*alpha*.55*distance_fade)
	if distance_fade>0:
		sprite_at(5,foot-Vector2(0,w*.89),w,sin(age*93)*.015,distance_fade)
	if elapsed>.25:
		caption(cue.title,Vector2(836,466-elapsed*93),67 if quad else 60,Color("e35718"),smoothstep(.29,.45,elapsed)*alpha)
