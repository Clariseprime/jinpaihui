extends Node2D

# 原创透明图集，按冰晶、火焰、岩层分行。牌面始终绘制在特效前。
const ATLAS=preload("res://assets/doudizhu/dark_primal.res")
const CELLS=[
	Rect2(19,3,375,402),Rect2(449,9,355,399),Rect2(849,3,393,407),
	Rect2(78,417,265,417),Rect2(418,417,409,414),Rect2(837,448,412,348),
	Rect2(8,841,401,404),Rect2(440,862,370,357),Rect2(831,835,421,417)]
var element:int
var half:float
var winner:bool
var critical:bool
var victim:bool
var age:=0.
var impact:=Vector2.ZERO

# 图集像素参与受光。只在暗牌的元素层处理，牌面和文字不参与。
const SURFACE="""
shader_type canvas_item;
uniform int kind;
float h(vec2 p){return fract(sin(dot(p,vec2(41.3,79.7)))*4651.43);}
float noise(vec2 p){
	vec2 a=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(h(a),h(a+vec2(1,0)),f.x),mix(h(a+vec2(0,1)),h(a+1.),f.x),f.y);
}
varying vec4 ink;
void vertex(){ink=COLOR;}
void fragment(){
	vec2 uv=UV;
	vec2 px=uv/TEXTURE_PIXEL_SIZE;
	float time=TIME;
	if(kind==2){
		vec2 flow=px*.018+vec2(.0,time*1.85);
		float curl=noise(flow)+.38*noise(flow*2.63);
		uv+=TEXTURE_PIXEL_SIZE*vec2(10.*(curl-.69),8.*(noise(flow+2.)-.5));
	}
	vec4 tex=texture(TEXTURE,uv);
	float lum=dot(tex.rgb,vec3(.299,.587,.114));
	vec3 c=tex.rgb;
	if(kind==0){
		// 折射面偏蓝，窄高光随观察角扫过切面。
		float facing=lum+noise(floor(px*.038))*.09;
		float band=sin(px.x*.023-px.y*.013+time*2.7+facing*5.);
		float glint=smoothstep(.91,1.,band)*smoothstep(.46,.93,lum);
		c=mix(vec3(.025,.23,.64),vec3(.34,.9,1.),smoothstep(.23,.76,lum));
		c+=vec3(.78,.45,.25)*smoothstep(.75,.99,lum)+glint*vec3(.56,.37,.28);
		c+=.17*(tex.rgb-vec3(lum));
	}else if(kind==1){
		// 低亮度断口与热裂纹分离，岩面明暗不随火光一起闪。
		float grit=noise(px*.24)*.13+noise(px*.066)*.18;
		float fissure=smoothstep(.68,.89,lum+grit*.29);
		float heat=.73+.27*sin(time*3.6+px.x*.045);
		c=tex.rgb*(.67+grit)*vec3(.89,.86,.92);
		c+=vec3(.65,.31,.065)*fissure*heat;
		c+=vec3(.12,.12,.13)*smoothstep(.48,.56,lum)*grit;
	}else if(kind==2){
		float heat=lum*.86+tex.a*.16+.11*(noise(px*.046+vec2(0.,time*3.))-.5);
		c=mix(vec3(.81,.045,.007),vec3(1.,.42,.014),smoothstep(.29,.65,heat));
		c=mix(c,vec3(1.,.97,.63),smoothstep(.63,.94,heat));
		tex.a*=smoothstep(.015,.35,tex.a);
	}
	COLOR=vec4(mix(tex.rgb,c,kind==1?.20:.36),tex.a)*ink;
}
"""
var vertical_seat:=false
static var surface_shader:Shader
func make_surface():
	if not surface_shader:
		surface_shader=Shader.new()
		surface_shader.code=SURFACE
	var mat:=ShaderMaterial.new()
	mat.shader=surface_shader
	mat.set_shader_parameter("kind",element)
	material=mat


func setup(width:float,kind:int,won:bool,crit:bool,struck:bool,point:Vector2):
	half=width*.5
	element=kind
	if kind!=3:make_surface()
	winner=won
	critical=crit
	victim=struck
	impact=point
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _process(delta:float):
	age+=delta
	queue_redraw()
	

func stamp(cell:int,pos:Vector2,w:float,h:float,angle:float,opacity:=1.):
	if opacity<=0.:return
	draw_set_transform(pos,angle)
	draw_texture_rect_region(ATLAS,Rect2(-w*.5,-h*.5,w,h),CELLS[cell],Color(1,1,1,opacity))

func _draw():
	var t:=age-.09
	if t<0.:return
	var grow:=smoothstep(0.,.24,t)*(1.+.23*sin(PI*clampf(t/.39,0.,1.)))
	var power:=minf(1.,grow)*(1. if winner else .99-.14*smoothstep(.55,1.25,t))
	if element==3:
		# 零散电火花，不画整圈边框。
		for j in 13:
			var u:=fposmod(t*1.27+j*.618,1.)
			var pos:=Vector2(sin(j*14.)*half,(-1 if j%2 else 1)*(56.+u*35.))
			var v:=sin(u*PI)
			draw_set_transform(pos,t+j)
			draw_texture_rect_region(ATLAS,Rect2(-4,-9,8,18),CELLS[5],Color(1.,.66,1.,v*power))
		return
	var count:=maxi(3,ceili(half/(33. if element==1 else 25.)))
	for k in count+1:
		var f:=float(k)/count
		var x:=lerpf(-half,half,f)
		var side:=-1. if f<.5 else 1.
		var corner:=k==0 or k==count
		var wave:=sin(k*27.67+half*.026+1.7)
		var edge:=1. if corner else (.42 if abs(x)<90 else .76)
		match element:
			0:
				var height:=(76.+wave*17.+sin(t*3.+k)*5.)*grow
				stamp(0,Vector2(x, -46.-edge*13.),62.,height*edge+21.,side*.38+wave*.18,power)
				stamp(1,Vector2(x,61.),48.,(37.+wave*11.)*edge,wave,power)
				if edge>.5:stamp(1,Vector2(x,-65.),39.,24.,wave,power)
				if corner:
					stamp(0,Vector2(x,5.),101.,104.*grow,side*1.53,power)
					stamp(2,Vector2(x+side*39.,-35.+sin(t*2.)*5.),36.,36.,t*.6,power)
			1:
				# 每块石头独立冲出、翻滚、落地再小幅回弹。
				var u:=maxf(0.,t-.09*absf(wave))
				var flight:=clampf(u/.43,0.,1.)
				var jump:=4.*flight*(1.-flight)*(19.+wave*12.)+7.*absf(sin(19.*u))*exp(-3.*u)
				var size:=(66.+wave*19.)*smoothstep(0.,.13,u)
				var angle:=wave*.67+side*flight*.72+.07*sin(t*2.+k)
				if vertical_seat and corner:
					x-=side*15.
					size*=.93
					jump*=.53
				var h:=edge*size
				stamp(6+k%2,Vector2(x,-48.-edge*(jump+7.)),size*.95,h,angle,power)
				stamp(7-k%2,Vector2(x+wave*8.,53.+jump*.53),size*.83,h*.76,-angle,power)
				if corner:
					stamp(6,Vector2(x+side*((32. if vertical_seat else 12.)+jump*.5),-13.),size*.94,size*.86,-angle,power)
					stamp(7,Vector2(x+side*((29. if vertical_seat else 15.)+jump),16.),size*.81,size*.76,angle,power)
			2:
				# 错开根部焰团和升腾的细焰，旧焰消散时已有新焰补位。
				var flick:=sin(t*(8.+2.*wave)+k*2.5)
				var dx:=8.*sin(k*27.3+t*3.)
				stamp(4,Vector2(x+dx,-45.),83.+19.*wave,(63.+18.*flick)*edge*grow+21.,.18*flick,power)
				stamp(4,Vector2(x,51.),58.,edge*(41.+flick*13.),PI+wave*.54,power)
				for j in 2:
					var u:=fposmod(t*(1.52+.25*wave)+k*.382+j*.5,1.)
					var a:=power*sin(u*PI)
					var h:=(63.+wave*21.)*edge*(1.+u*.31)
					var tip:=Vector2(x+dx+sin(5.*u+k)*11.,-38.-u*edge*54.)
					stamp(3,tip,36.+wave*10.,h,.22*flick+.27*wave,a)
				if corner:
					stamp(4,Vector2(x+side*6.,6.),74.,112.+flick*15.,side*.35,power)
					stamp(3,Vector2(x+side*27.,-13.+flick*13.),40.,94.,-side*.24,power)
	# 首次破裂时碎屑飞出，随后仅保留轻微环境运动。
	for j in 30:
		var side:=-1. if j%2 else 1.
		var seed_f:=fposmod(j*.618034,.999)
		var u:=fposmod(t*(.8+seed_f)+j*.373,1.)
		var x:=side*half*(.28+seed_f*.72)
		var y:=-58. if j%3 else 58.
		var pos:=Vector2(x+side*u*39.,y+signf(y)*u*(21.+seed_f*30.))
		var a:=power*sin(u*PI)
		if element==0:
			stamp(2 if j%3==0 else 1,pos,12.+seed_f*8.,14.,u*4.,a)
		elif element==1:
			pos.y+=u*u*78.-u*56.
			stamp(6+j%2,pos,11.+seed_f*15.,10.+seed_f*15.,u*5.+j,a)
		else:
			pos.y-=u*u*46.
			pos.x+=9.*sin(u*5.+j)
			stamp(5,pos,19.,16.,-.74+side*.38,a)
	var u:=clampf((age-.43)/.48,0.,1.)
	if (critical or victim) and u>0. and u<1.:
		var point:=impact if critical else Vector2(half+19.,0.)
		var burst:=sin(pow(u,.53)*PI)
		stamp(8,point,210.*burst,148.*burst,-.18,1.-u)
		for k in 12:
			var angle:=TAU*k/12.
			var at:=point+Vector2.from_angle(angle)*Vector2(141.,70.)*sqrt(u)
			stamp(5,at,15.,69.*(1.-u),angle+1.3,1.-u)
