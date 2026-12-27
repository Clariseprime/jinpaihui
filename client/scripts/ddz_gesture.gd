extends MeshInstance2D

const JOINT_SHADER = preload("res://scripts/ddz_joints.gdshader")
var seat: int
var clock := 0.0
var age := 10.0
var action := ""
var source: TextureRect
var atlas: AtlasTexture
var deal_left := 0.0
var deal_gap := .26
var focus_seat := -1

# Art order: player slots, then Roster.IDS. Fan centre in the cropped portrait,
# tempo, gesture strength, signature and bias towards a second glance.
enum { FLICK, LOUNGE, STUDY, SLAM, POISE, RHYTHM, WATCH }
const STYLES=[
	[.86,.43,.84,.80,POISE,.35], # 翡翠佳人 留腕
	[.75,.42,1.14,.94,LOUNGE,.28], # 墨弦 倚背反手
	[.87,.45,.79,.71,STUDY,.90], # 青瓷 托腮复看
	[.83,.41,1.22,1.12,SLAM,.18], # 赤雀 抢拍
	[.72,.39,.72,.75,LOUNGE,.41], # 星仪 仰首
	[.68,.41,1.08,.97,RHYTHM,.49], # 弦歌 双拍
	[.63,.41,.90,.66,WATCH,.77], # 清荷 先观察
	[.73,.74,.81,.72,WATCH,.57], # 宋晚棠
	[.64,.75,1.09,.87,LOUNGE,.23], # 洛川
	[.81,.73,1.16,1.06,FLICK,.62], # 林知月
	[.61,.76,.73,.65,STUDY,.71], # 周伯言
	[.74,.65,1.05,.91,RHYTHM,.34], # 苏曼青
	[.80,.64,1.21,1.08,LOUNGE,.16], # 顾辰
	[.82,.65,.96,1.04,SLAM,.69], # 沈知夏
	[.79,.66,.89,.76,STUDY,.46], # 乔安娜
	[.76,.67,.86,.88,POISE,.22], # 艾琳
	[.84,.66,1.18,1.13,RHYTHM,.32], # 娜迪娅
	[.75,.62,.70,.57,POISE,.85], # 许静宜
	[.75,.64,.93,.74,WATCH,.42], # 唐若兰
	[.80,.62,1.12,1.04,FLICK,.31], # 温明珠
]
var style:Array=STYLES[0]
var character:=0
var pending:=""
var wait_time:=0.

func grip() -> Vector2:
	if source.texture!=atlas: sync_art()
	var center:=Vector2(style[0],style[1])
	if seat==2: center.x=1.-center.x
	return source.get_parent().position+source.position+source.size*center

func after(kind:String,delay:float) -> void:
	pending=kind
	wait_time=delay

func bind(actor: TextureRect, index: int) -> void:
	source=actor
	seat=index
	var grid:=PlaneMesh.new()
	grid.orientation=PlaneMesh.FACE_Z
	grid.size=Vector2.ONE
	grid.subdivide_width=31
	grid.subdivide_depth=35
	mesh=grid
	var skin:=ShaderMaterial.new()
	skin.shader=JOINT_SHADER
	skin.set_shader_parameter("near_side",seat==0)
	material=skin
	source.add_child(self)
	source.self_modulate.a=0.0
	source.resized.connect(fit_mesh)
	sync_art()

func sync_art() -> void:
	atlas=source.texture as AtlasTexture
	if not atlas: return
	texture=atlas.atlas
	var dims:=texture.get_size()
	var a:Vector2=(atlas.region.position+Vector2.ONE)/dims
	var b:Vector2=(atlas.region.size-Vector2.ONE*2.)/dims
	material.set_shader_parameter("region",Vector4(a.x,a.y,b.x,b.y))
	character=int(atlas.get_meta("persona"))
	# Preserve the source aspect ratio, anchoring the bottom behind the rail.
	if seat!=0:
		var ratio:=atlas.region.size.aspect()
		var height:=minf(307.,254./ratio)
		var extra:=(height*ratio-226.)*.5
		source.offset_left=-extra
		source.offset_right=extra
		# Wen Mingzhu's open palm sits low on the canvas. Keep her wrist above the nameplate.
		source.offset_bottom=-21.0 if character==19 else 0.0
		source.offset_top=305.+source.offset_bottom-height
	var anchors:=[Vector2(.38,.255),Vector2(.29,.283),Vector2(.48,.304),Vector2(.29,.27),
		Vector2(.39,.30),Vector2(.35,.34),Vector2(.31,.33)]
	var neck:Vector2=anchors[character] if character<7 else Vector2(.50,.455)
	material.set_shader_parameter("neck",neck)
	style=STYLES[character]
	material.set_shader_parameter("fan",Vector2(style[0],style[1]))
	material.set_shader_parameter("identity",character)
	fit_mesh()

func fit_mesh() -> void:
	if source.size.y<=0.: return
	material.set_shader_parameter("aspect",source.size.aspect())
	position=source.size*.5
	scale=source.size*Vector2(-1 if seat==2 else 1,1)

func cue(kind:String) -> void:
	if kind=="look" and (age<.62 or not pending.is_empty()): return
	pending=""
	action=kind
	age=0.0
	deal_left=0.

func receive(duration:float,gap:float,delay:float) -> void:
	cue("draw")
	deal_left=duration
	deal_gap=gap
	age=-delay

func tick(delta:float,active:int) -> void:
	if source.texture!=atlas: sync_art()
	if not atlas or not is_visible_in_tree(): return
	if pending!="":
		wait_time-=delta
		if wait_time<=0.: cue(pending)
	clock+=delta
	age+=delta
	if deal_left>0.:
		deal_left-=delta
		if deal_left<=0.: cue("look")
	elif active!=focus_seat and active==seat and age>.7 and pending.is_empty():
		cue("look")
	focus_seat=active
	var speed:float=style[2]
	var force:float=style[3]
	var habit:int=style[4]
	var t:=clock*speed+character*1.35+.28*sin(clock*.57+seat)
	var breath:=sin(t*1.72)+.24*sin(t*2.4)
	var pause:=maxf(0.,sin(t*.78+.46*sin(t*.43)))**8
	var nod:=.012*sin(t*1.14)
	var lean:=.008*breath
	var wrist:=.019*sin(t*1.6-.8)
	var reach:=0.
	var turn:=0.
	match habit:
		FLICK: wrist-=.086*pause
		LOUNGE: lean-=.037*pause
		STUDY: nod+=.068*pause
		SLAM: reach+=.018*pause
		POISE: nod-=.038*pause
		RHYTHM: wrist+=.063*pause*sin(t*13.)
		WATCH: turn+=.025*pause
	var a:=age*speed
	var beat:=sin(PI*clampf(a/.68,0.,1.))
	var hold:=smoothstep(0.,.32,a)*(1.-smoothstep(.59,1.13,a))
	if age>=0.:
		match action:
			"draw":
				var catch_card:=sin(PI*fmod(age,deal_gap*3.)/(deal_gap*3.))**2
				reach=.036*catch_card
				wrist-=.079*catch_card
				nod+=.036+.017*sin(age*5.)
				lean+=.014
			"look":
				nod+=.095*hold
				wrist-=.18*hold
				lean+=.031*hold
				turn-=.025*hold*float(style[5])
				nod+=.04*float(style[5])*sin(PI*clampf((a-.72)/.55,0.,1.))
			"play","bomb":
				var slam:=action=="bomb" or habit==SLAM
				var launch:=smoothstep(.025,.16,a)*(1.-smoothstep(.19,.64,a))
				var pull:=sin(PI*clampf(a/.105,0.,1.))
				lean+=(.086 if slam else .041)*launch-.017*pull
				wrist+=(.15 if slam else .084)*launch-.103*pull
				reach=(.082 if slam else .061)*launch
				if habit==FLICK: wrist+=.07*sin(14.*a)*beat
				if habit==RHYTHM: reach+=.021*sin(21.*a)*beat
				nod+=(.076 if slam else -.046)*launch
			"pass":
				if habit in [WATCH,STUDY,POISE]: turn=.033*sin(a*13.)*beat
				elif habit in [RHYTHM,FLICK]: wrist+=.15*sin(a*17.)*beat
				else: lean-=.067*beat
				nod-=.052*beat
			"hit":
				lean-=.082*beat
				nod-=.064*beat
				wrist-=.11*beat
			"last":
				lean-=.066*hold
				nod-=.093*hold
				wrist+=.061*hold
			"win":
				lean-=.071*hold
				nod-=.10*hold-.041*sin(15.*a)*beat
				wrist-=.085*hold
			"loss":
				lean+=.042*hold
				nod+=.14*hold
				turn+=.023*sin(a*12.)*hold
				wrist+=.106*hold
	# Supported chins move with the shoulder, without slipping off the fingers.
	var supported:=character in [2,6,7,10,14,18]
	var pitch:=nod*(.19 if supported else .38)
	var roll:=wrist*(.31 if seat==0 else -.22)
	material.set_shader_parameter("pose",Vector4(lean*.35,pitch,roll,reach*.25)*force)
	material.set_shader_parameter("idle",Vector2(turn*.75,breath*.0038))
