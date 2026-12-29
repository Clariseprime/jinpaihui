extends Node2D

# 只读本轮已经入账的流水。任何时候跳过或离桌，都不会再次操作钱包。
const FX=preload("res://scripts/doudizhu/dark_elements.gd")
const RIBBON=preload("res://assets/doudizhu/dark_banners.png")
const SKIN=preload("res://assets/doudizhu/ui_skin_v7.png")
const BACK=preload("res://assets/doudizhu/card_back_lake.png")
const STRIPS=[Rect2(0,0,1254,250),Rect2(0,253,1254,246),Rect2(0,505,1254,235),Rect2(0,744,1254,239),Rect2(0,987,1254,267)]
const AT=[Vector2(836,745),Vector2(449,573),Vector2(836,424),Vector2(1223,573)]
const TARGET=[Vector2(836,808),Vector2(167,417),Vector2(1018,143),Vector2(1505,417)]
const CENTER=Vector2(836,531)
const TYPES=["单牌","对子","三带","炸弹"]
const ART=[3,2,1,0]
# 演出统一按真实秒推进。亮牌、命中与到账共用一条时间轴。
const FLIP_GAP:=1.0
const HIT:=3.08
const CRIT:=3.96
const DEAL_FLIGHT:=.25
const DECOR=preload("res://assets/doudizhu/dark_deco.png")
const CASH=[Rect2(20,78,1212,249),Rect2(10,923,1234,264)]
var table
var rows:Dictionary
var clock:=0.
var stages:=[]
var end_time:=0.
var shown:=[]
var times:={}
var done:=false
var round_intro:=false
var controls:=[]
var notes:Node2D
var paths:=[]
var last_group:=4

func intro(host):
	table=host
	round_intro=true
	var lead:=1.84 if host.game.round_no>1 else .96
	end_time=lead
	var order:Array=host.carried[0]+host.game.arrivals[0]
	var sorted_hand:Array=host.game.hands[0]
	var count:=[0,0,0,0]
	var nodes:=[[],[],[],[]]
	for node in host.layer.get_children():
		if node.has_meta("deal_ui"):
			controls.append(node)
			node.hide()
		if not node.has_meta("seat"):continue
		var i:int=node.get_meta("seat")
		if i==0:
			var idx:=order.find(node.card_id)
			if idx<0:idx=sorted_hand.find(node.card_id)
			var dest:Vector2=node.position
			node.position.x+=node.exposed_width*(idx-sorted_hand.find(node.card_id))
			node.z_index=idx+1
			node.last_card=idx==sorted_hand.size()-1
			node.queue_redraw()
			sort_cards.append([node,dest])
		if not node.get_meta("kept"):nodes[i].append(node)
	nodes[0].sort_custom(func(a,b):return a.position.x<b.position.x)
	for i in 4:
		if i:
			nodes[i].sort_custom(func(a,b):return not a.face_down and b.face_down)
			if nodes[i].size():host.layer.get_node("Count%d"%i).text="%d张"%host.carried[i].size()
		for node in nodes[i]:
			var launch:float=lead+count[i]*.20
			paths.append([node,node.position,launch,i,count[i]])
			end_time=maxf(end_time,launch+DEAL_FLIGHT+.33)
			node.hide()
			count[i]+=1
	beat(.17,"round")
	var beats:int=count.max()
	for k in beats:
		beat(lead+k*.20+.16,"deal",-6. if k==0 or k==beats-1 else -8.)
	beat(end_time-.25,"shuffle")
	z_index=20
	queue_redraw()

var sounds:=[]
func beat(at:float,key:String,db:=-8.):
	sounds.append([at,key,db])

var sort_cards:=[]
func align_hand(f:float):
	for pair in sort_cards:
		var card=pair[0]
		if pair.size()==2:pair.append(card.position.x)
		card.position.x=lerpf(pair[2],pair[1].x,smoothstep(0.,1.,f))
		if f>=1.:
			card.z_index=0
			card.last_card=card.card_id==table.game.hands[0].back()
			card.queue_redraw()

func play(host,actors:Dictionary):
	table=host
	rows=actors
	beat(0.,"rush")
	beat(.18,"land")
	var t:=.94
	for seat in [3,2,1,0]:
		if not rows.has(seat):continue
		times[seat]=t
		beat(t-.095,"flip",-11.)
		beat(t+.06,["ice","rock","fire","crit"][host.game.plays[seat].group],-10.)
		if seat==0:
			rows[seat].get_node("Kind").hide()
			rows[seat].get_node("Elements").hide()
			if rows[seat].has_node("Glow"):rows[seat].get_node("Glow").hide()
		else:
			rows[seat].hide()
			rows[seat].process_mode=Node.PROCESS_MODE_DISABLED
		t+=FLIP_GAP
	var cursor:=t+1.05
	for group in [3,2,1,0]:
		var transfers:=[]
		var sums:=[0,0,0,0]
		var crits:={}
		for entry in host.game.records:
			var a:int=entry[0]
			var b:int=entry[1]
			if host.game.plays[b].group!=group or entry[2]<=0:continue
			transfers.append(entry)
			sums[a]-=entry[2]
			sums[b]+=entry[2]
			if entry[3]>0:crits[a]=entry[3]
		if transfers.is_empty():continue
		var duration:=6.35 if crits.is_empty() else 7.55
		var payout:=3.85 if crits.is_empty() else 5.12
		stages.append({"start":cursor,"duration":duration,"payout":payout,"group":group,"entries":transfers,"net":sums,"crits":crits})
		beat(cursor,"rush")
		beat(cursor+1.1,"land")
		beat(cursor+2.36,"rush",-8.)
		beat(cursor+HIT,["ice","rock","fire","crit"][group],-4.)
		if not crits.is_empty():beat(cursor+CRIT,"crit",-4.)
		beat(cursor+payout,"notes")
		beat(cursor+payout+1.414,"payout",-6.)
		cursor+=duration
	end_time=cursor+.26
	if table.game.finished:table.action.hide()
	# 现金流在文字和牌面后方，避免飞行时遮住点数。
	notes=Node2D.new()
	table.layer.add_child(notes)
	table.layer.move_child(notes,0)
	notes.draw.connect(draw_payments)
	for stage in stages:
		if stage.group==3:storm(stage)

func balances(at:float):
	var displayed:Array=table.game.bank.duplicate()
	for stage in stages:
		var payout:=float(stage.payout)
		if at<stage.start+payout+1.414:
			for i in 4:displayed[i]-=stage.net[i]
	for i in 4:
		table.layer.get_node("Cash%d"%i).text=("我的现金   ¥ %d" if i==0 else "¥ %d")%displayed[i]
	if table.layer.has_node("Total"):
		table.layer.get_node("Total").add_theme_color_override("font_color",table.net_color(displayed[0]-table.game.initial))
		table.layer.get_node("Total").text="本局净额   %+d"%(displayed[0]-table.game.initial)

func expose(i:int):
	if i in shown:return
	shown.append(i)
	rows[i].process_mode=Node.PROCESS_MODE_INHERIT
	rows[i].show()
	rows[i].get_node("Kind").show()
	rows[i].get_node("Elements").show()
	if rows[i].has_node("Glow"):rows[i].get_node("Glow").show()
	table.rigs[i].cue("bomb" if table.game.plays[i].group==3 else "play")

func finish():
	if done:return
	done=true
	for i in rows:
		expose(i)
		rows[i].get_node("Net").show()
		rows[i].position=AT[i]
	for node in controls:
		node.show()
		node.create_tween().tween_property(node,"modulate:a",1.,.13).from(0.)
	for path in paths:path[0].show()
	if notes:notes.hide()
	if round_intro:
		align_hand(1.)
		for i in range(1,4):
			var n:int=table.game.hands[i].size()
			if n:table.layer.get_node("Count%d"%i).text="%d张"%n
	if not round_intro:
		balances(end_time)
		if table.game.finished:
			table.action.show()
		else:
			# 回调绑定本轮节点，离桌时自动取消。
			create_tween().tween_interval(.28).finished.connect(table.advance)
		if table.layer.has_node("Summary"):table.layer.get_node("Summary").show()
	hide()
	set_process(false)

func _process(delta:float):
	clock+=delta
	for entry in lights:
		var local_time:float=clock-entry[1]
		entry[0].visible=local_time>=0. and local_time<.65
		if entry[0].visible:entry[0].material.set_shader_parameter("elapsed",local_time)
	while not sounds.is_empty() and sounds[0][0]<=clock:
		var sound:Array=sounds.pop_front()
		table.cue(sound[1],sound[2])
	if notes:notes.queue_redraw()
	if clock>=end_time:
		finish()
		return
	for path in paths:
		if clock>=path[2]+DEAL_FLIGHT and not path[0].visible:
			path[0].show()
			if path[3]:
				var n:int=table.carried[path[3]].size()+path[4]+1
				table.layer.get_node("Count%d"%path[3]).text="%d张"%n
	if round_intro and clock>end_time-.27:align_hand((clock-end_time+.27)/.27)
	for i in rows:
		if clock>=times[i]:expose(i)
	for stage in stages:
		var payout:=float(stage.payout)
		if clock>=stage.start+payout+1.414 and stage.group<last_group:
			last_group=stage.group
			balances(clock)
		var u:float=clock-stage.start-HIT
		if u<0. or u>.32:continue
		for a in stage.crits:
			rows[a].position=AT[a]+Vector2(13.,7.)*sin(86.*u)*maxf(0.,1.-u/.26)
	queue_redraw()

func sprite(tex:Texture2D,region:Rect2,pos:Vector2,dim:Vector2,rot:=0.,opacity:=1.):
	draw_set_transform(pos,rot)
	draw_texture_rect_region(tex,Rect2(-dim*.5,dim),region,Color(1,1,1,opacity))

func stamp(index:int,pos:Vector2,d:float,rot:=0.,alpha:=1.):
	sprite(FX.ATLAS,FX.CELLS[index],pos,Vector2.ONE*d,rot,alpha)

static var light:GradientTexture2D

# 命中核心、横向光晕和飞散的金屑分开衰减。
func flash(p:Vector2,t:float,span:float):
	if not light:
		light=GradientTexture2D.new()
		light.width=256
		light.height=256
		light.fill=GradientTexture2D.FILL_RADIAL
		light.fill_from=Vector2(.5,.5)
		light.fill_to=Vector2(1.,.5)
		light.gradient=Gradient.new()
		light.gradient.offsets=PackedFloat32Array([0.,.12,.32,.62,1.])
		light.gradient.colors=PackedColorArray([Color("ffffeaff"),Color("ffed89ff"),Color("ffac20bd"),Color("ff66054a"),Color("ff540000")])
	var f:=clampf(t,0.,1.)
	var d:=span*(.54+.46*smoothstep(0.,.19,f))
	var a:=1.-smoothstep(.14,1.,f)
	sprite(light,Rect2(0,0,256,256),p,Vector2(d,d*.92),0.,a)
	sprite(light,Rect2(0,0,256,256),p,Vector2(d*1.56,d*.083),-.08,a)
	sprite(light,Rect2(0,0,256,256),p,Vector2(d*.061,d*.96),.09,a)
	for j in 24:
		var dir:=Vector2.from_angle(j*2.4)
		var at:=p+dir*span*(.15+.027*(j%11))*sqrt(f)
		sprite(FX.ATLAS,FX.CELLS[5],at,Vector2(13.,(38.+j%5*14.)*a),dir.angle()+1.57,a)

func cash(pos:Vector2,d:float,angle:float):
	var icon:Texture2D=table.MONEY
	sprite(icon,Rect2(Vector2.ZERO,icon.get_size()),pos,Vector2.ONE*d,angle)

# 局部加色光层。时间由对局导演传入，暂停和离桌跟随同一条时间轴。
const STORM="""
shader_type canvas_item;
render_mode blend_add, unshaded;
uniform vec2 extent;
uniform float elapsed;
uniform float seed;
uniform int mode;
float hash(float n){return fract(sin(n+seed)*4375.37);}
float noise(float x){
	float i=floor(x);float f=fract(x);
	return mix(hash(i),hash(i+1.),smoothstep(0.,1.,f))-.5;
}
float ridge(float x,float t){
	return noise(x*7.+t)*16.+noise(x*19.-t*2.)*7.+noise(x*57.+t)*3.+noise(x*140.-t)*1.5;
}
vec3 beam(float d){
	return vec3(.16,.34,1.)*exp(-d*.064)*.64+vec3(.25,.73,1.)*exp(-d*.3)+vec3(1.,1.,1.)*exp(-d*.75);
}
void fragment(){
	vec2 p=(UV-.5)*extent;
	float t=elapsed;
	vec3 light=vec3(0.);
	if(mode==0){
		float x=UV.x;
		float tm=t*6.;
		float w=sin(3.14159*x);
		float y=ridge(x,tm)*w;
		float d=abs(p.y-y);
		float head=smoothstep(0.,.31,t)*1.12;
		float gate=(1.-smoothstep(head-.09,head,x))*smoothstep(0.,.08,t)*(1.-smoothstep(.34,.57,t));
		light=beam(d)*(.81+.27*sin(tm*21.+x*16.));
		for(int i=0;i<3;i++){
			float u=x-.18-float(i)*.244;
			float side=i==1?-1.:1.;
			float b=y+side*(u*185.+ridge(x+3.,tm)*smoothstep(0.,.04,u));
			light+=beam(abs(p.y-b)*2.3)*smoothstep(0.,.01,u)*(1.-smoothstep(.02,.18,u))*.64;
		}
		light+=vec3(.67,.94,1.)*exp(-length(vec2((x-head+.06)*extent.x,p.y-y))*.05);
		light*=gate*(1.-smoothstep(49.,74.,abs(p.y)));
	}else{
		float r=length(p);
		float a=atan(p.y,p.x+.0001);
		float q=t*6.;
		if(mode==1){
			float d=length(max(abs(p)-vec2(extent.x*.5-118.,47.),vec2(0.)));
			float env=smoothstep(0.,.17,t)*(1.-smoothstep(.18,.52,t));
			light=vec3(.67,.17,1.)*exp(-d*.026)*env*.82;
			light+=vec3(1.,.89,1.)*exp(-d*.053)*exp(-abs(t-.18)*23.)*.85;
			light+=vec3(.72,.45,1.)*exp(-abs(p.y)*.14-abs(p.x)*.009)*env;
            light*=1.-smoothstep(.32,.498,max(abs(UV.x-.5),abs(UV.y-.5)));
		}else{
			float env=smoothstep(0.,.056,t)*(1.-smoothstep(.15,.64,t));
			float ring=34.+47.*sqrt(t)+ridge(a, q)*.68;
			float d=abs(r-ring);
			light=vec3(.45,.08,1.)*exp(-r*.017)*2.3+vec3(.73,.31,1.)*exp(-d*.10);
			light+=vec3(.8,.87,1.)*exp(-d*.49)*smoothstep(-.26,.3,noise(a*3.+q));
			light+=vec3(.95,.92,1.)*exp(-r*.019-t*9.)*3.2;
			light+=vec3(.84,.58,1.)*pow(max(0.,noise(a*12.+.2)*2.),4.)*exp(-r*.017)*1.65;
			light*=env*(1.-smoothstep(103.,148.,r))*.88;
		}
	}
	COLOR=vec4(light,1.);
}
"""
static var storm_shader:Shader
var lights:=[]
func light_layer(parent:Node,center:Vector2,extent:Vector2,angle:float,mode:int,start:float):
	if not storm_shader:
		storm_shader=Shader.new()
		storm_shader.code=STORM
	var plane:=ColorRect.new()
	plane.size=extent
	plane.pivot_offset=extent*.5
	plane.position=center-plane.pivot_offset
	plane.rotation=angle
	plane.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat:=ShaderMaterial.new()
	mat.shader=storm_shader
	mat.set_shader_parameter("mode",mode)
	mat.set_shader_parameter("extent",extent)
	mat.set_shader_parameter("seed",center.x*.07)
	plane.material=mat
	parent.add_child(plane)
	plane.hide()
	lights.append([plane,start])

func storm(stage:Dictionary):
	var charged:={}
	for pair in stage.entries:
		var src:Vector2=AT[pair[1]]
		var dst:Vector2=TARGET[pair[0]]
		if table.night and pair[0] in [1,3]:dst.y=343
		var hit:float=stage.start+HIT
		if not charged.has(pair[1]):
			charged[pair[1]]=true
			var width:float=rows[pair[1]].get_node("Glow").size.x
			light_layer(self,src,Vector2(width+118.,320.),0.,1,hit-.87)
		light_layer(notes,(src+dst)*.5,Vector2(src.distance_to(dst),150.),(dst-src).angle(),0,hit-.29)
		light_layer(self,dst,Vector2(300,300),0.,2,hit-.04)


func draw_payments():
	for stage in stages:
		var dt:float=clock-stage.start-stage.payout
		if dt<0. or dt>1.42:continue
		for entry in stage.entries:
			var source:=account(entry[0])
			var endpoint:=account(entry[1])
			var icon:Texture2D=table.MONEY
			for j in 7:
				var f:=(dt-j*.084)/.91
				if f<0. or f>1.:continue
				var pt:=source.lerp(endpoint,smoothstep(0.,1.,f))
				var lift:=sin(f*PI)
				var bend:=Vector2(48.*sin(j*7.),-98.+43.*cos(j*3.))
				if 0 in [entry[0],entry[1]]:
					bend.y=85.+j*9.
					if 2 in [entry[0],entry[1]]:bend.x-=192.
					if 1 in [entry[0],entry[1]]:bend.x+=274.
				pt+=bend*lift
				pt.y=minf(pt.y,897.)
				var dim:=Vector2.ONE*(36.+lift*21.)
				notes.draw_set_transform(pt,sin(f*TAU+j)*.34)
				notes.draw_texture_rect(icon,Rect2(-dim*.5,dim),false)

func account(i:int)->Vector2:
	var label:Label=table.layer.get_node("Cash%d"%i)
	return label.position+(Vector2(7.,27.) if i==0 else Vector2(2.,18.))

func word(s:String,pos:Vector2,size:int,ink:=Color("fff193"),scale_factor:=1.,angle:=0.):
	draw_set_transform(pos,angle,Vector2.ONE*maxf(.001,scale_factor))
	var font:Font=table.display_font if table.display_font else table.font
	var start:=Vector2(-310,size*.32)
	draw_string_outline(font,start+Vector2(0,4),s,HORIZONTAL_ALIGNMENT_CENTER,620,size,9,Color("490d0fe0"))
	draw_string_outline(font,start,s,HORIZONTAL_ALIGNMENT_CENTER,620,size,7,Color("6d0c03") if s=="暴击" else Color("823005"))
	draw_string(font,start,s,HORIZONTAL_ALIGNMENT_CENTER,620,size,ink)

func banner(title:String,art:int,u:float):
	if u<0. or u>=.94:return
	var enter:=smoothstep(0.,.18,u)
	var leave:=smoothstep(.75,.94,u)
	var p:=CENTER+Vector2(31*(enter+leave-1.),14.-u*14.)
	var envelope:=enter*(1.-leave)*(1.+.13*sin(PI*clampf((u-.06)/.26,0.,1.)))
	draw_set_transform(Vector2.ZERO)
	var width:=maxf(178.,title.length()*43.+71.) if clock>3. and not round_intro else 418.
	sprite(RIBBON,STRIPS[art],p,Vector2(width*1.42,113.)*envelope)
	word(title,p,39 if width<300. else 49,Color("fff0bc"),envelope*(.96+.09*u))
	for j in 13:
		var f:=fposmod(j*.618+u*.65,1.)
		stamp(5,p+Vector2((f-.5)*width,sin(17.*j+u*2.)*29.),16.,1.2,sin(PI*f)*envelope)

func _draw():
	if done:return
	if round_intro:
		if clock<end_time-.34:
			sprite(BACK,Rect2(Vector2.ZERO,BACK.get_size()),Vector2(836,408),Vector2(62,90))
		banner("第 %d 轮"%table.game.round_no,0,clock-.18 if table.game.round_no>1 else clock)
		for path in paths:
			var u:float=(clock-path[2])/DEAL_FLIGHT
			if u>=0. and u<1.:
				sprite(BACK,Rect2(Vector2.ZERO,BACK.get_size()),Vector2(836,408).lerp(path[1]+path[0].size*.5,1.-pow(1.-u,2.)),path[0].size*(.4+.6*u),.44*(1.-u))
		return
	for seat in times:
		if clock<times[seat]:
			var at:Vector2=AT[seat]
			if seat==0:continue
			var dt:float=times[seat]-clock
			var arrive:=smoothstep(0.,.62,clock)
			var launch:Vector2=TARGET[seat].lerp(at,arrive)
			sprite(BACK,Rect2(Vector2.ZERO,BACK.get_size()),launch,Vector2(76*smoothstep(0.,.19,dt),110),.14*(1.-arrive))
		elif clock-times[seat]<.34:
			var f:float=(clock-times[seat])/.34
			stamp(8,AT[seat],207.*sin(f*PI),-.15,1.-f)
	banner("对决时刻",0,clock)
	if stages.is_empty():return
	if stages[0].group!=3:banner("本轮无炸弹",0,clock-stages[0].start+1.)
	for stage in stages:
		var u:float=clock-stage.start
		if u>=0. and u<stage.duration:
			phase(stage,u)
			return

func phase(stage:Dictionary,u:float):
	var kind:int=stage.group
	var art:int=ART[kind]
	var payout:=float(stage.payout)
	banner("本轮有炸弹 · 只比炸弹" if kind==3 else TYPES[kind]+"结算",art,u)
	if u<.94:return
	for i in 4:
		if stage.net[i]<=0:continue
		var pos:Vector2=AT[i]
		if u<1.97:
			var v:=u-.94
			var s:=(1.+.1*sin(PI*v))*smoothstep(.14,.28,v)*(1.-smoothstep(.83,1.03,v))
			if v<.27:
				var zoom:=smoothstep(0.,.27,v)
				var start:=CENTER.lerp(pos,zoom)
				stamp(8,start,315.*sin(PI*zoom),-.12,.74)
				word("胜",start,79,Color("fff8ac"),(2.65-2.*zoom)*(1.-smoothstep(.72,1.,zoom)),-.08)
			pos.y-=60.+14.*v
			sprite(RIBBON,STRIPS[1],pos,Vector2(285,82)*s)
			cash(pos-Vector2(91,0)*s,47.*s,0.)
			word("胜 +%d"%stage.net[i],pos+Vector2(19,0)*s,38,table.net_color(stage.net[i]),s,-.04)
			stamp(8,pos+Vector2(-111,-10),145.,v,clampf(1.-v*3.,0.,1.))
		elif u<2.65:
			var v:=(u-1.97)/.68
			if kind!=3:stamp(8,pos,278.*sin(v*PI),v*.4,.84)
			if kind!=3:flash(pos,v,353.)
	for r in stage.entries:
		var src:Vector2=AT[r[1]]
		var dst:Vector2=TARGET[r[0]]
		if table.night and r[0] in [1,3]:dst.y=343
		var t:=(u-HIT+.65)/.65
		if t>=0. and t<1.32:
			var angle:=(dst-src).angle()
			if kind==2:
				draw_set_transform(Vector2.ZERO)
				var from:=clampf(t-.32,0.,1.)
				var to:=clampf(t,0.,1.)
				for j in 14:
					var f:=lerpf(from,to,j/14.)
					var e:=lerpf(from,to,(j+1)/14.)
					var a:=src.lerp(dst,f)+Vector2(0,-45.*sin(f*PI))
					var b:=src.lerp(dst,e)+Vector2(0,-45.*sin(e*PI))
					draw_line(a,b,Color("ff5207ac"),2.+j*1.85,true)
					draw_line(a,b,Color("fff37a"),1.+j*.65,true)
			for j in (0 if kind==3 else 22):
				var f:=t-j*.015
				if f<0. or f>1.:continue
				var pt:=src.lerp(dst,f)+Vector2(0,-45.*sin(f*PI))
				var d:=1.-j/23.
				if j==0:
					stamp([1,6,3,8][kind],pt,87.,angle+1.57)
				else:
					var trail:=pt+Vector2(sin(32.*j),cos(7.*j))*16.*(1.-d)
					stamp([2,7,5,5][kind],trail,36.*d,angle+1.57,d)
					if kind==2 and j%5==0:stamp(4,pt,51.*d,angle+1.57,d)
		if kind!=3 and u>=HIT and u<HIT+.73:
			var v:=(u-HIT)/.73
			var scale_fx:=sin(sqrt(v)*PI)
			flash(dst,v,225.)
			stamp(8,dst,258.*scale_fx,v,1.-v)
			for j in 14:
				var direction:=Vector2.from_angle(j*TAU/14.)
				stamp([1,7,3,5][kind],dst+direction*sqrt(v)*118.,45.*(1.-v),direction.angle()+1.57,1.-v)
	if u>=CRIT and u<CRIT+1.18:
		for i in stage.crits:
			var p:Vector2=AT[i]
			var v:=u-CRIT
			var k:=(1.+.47*(1.-smoothstep(.06,.31,v)))*(1.-smoothstep(.9,1.18,v))
			var drift:=smoothstep(.25,.72,v)
			var core:=p+Vector2(-38,0)
			if v<.8:
				stamp(8,core,335.*sin(sqrt(v/.8)*PI),-.17,1.-v/.8)
				flash(core,v/.8,392.)
			p+=Vector2(65.+81.*drift,-5.-40.*drift)
			if v>.13 and v<.98:
				var size_k:=k*smoothstep(.13,.23,v)*(1.-smoothstep(.8,.98,v))
				word("暴击",core+Vector2(-17,4)+Vector2(75,-29)*drift,46,Color("7b1103"),size_k,-.085)
				word("暴击",core+Vector2(-17,0)+Vector2(75,-29)*drift,46,Color("fff4ae"),size_k,-.085)
			word("×%d"%stage.crits[i],p,62,Color("ffdb28"),k,-.115)
	if u>=payout and u<payout+1.95:
		for i in 4:
			var amount:int=stage.net[i]
			if amount==0:continue
			var p:Vector2=[Vector2(836,847),Vector2(449,687),Vector2(1090,241),Vector2(1223,688)][i]
			if i==3:p=Vector2(1150,675)
			if i==2 and not table.game.hands[2].is_empty():p=Vector2(813,222)
			var elapsed:=u-payout
			var lift:=smoothstep(0.,.18,elapsed)*(1.-smoothstep(1.63,1.95,elapsed))
			p.y+=12.-elapsed*13.
			sprite(DECOR,CASH[1 if amount>0 else 0],p,Vector2(263,70)*lift)
			cash(p-Vector2(89,0)*lift,54.*lift,0.)
			word("%+d"%amount,p+Vector2(20,0)*lift,35,table.net_color(amount),lift)
