extends "res://scripts/screen_base.gd"

signal settings_requested
signal notice_requested(message:String)
signal leave_requested
const Match=preload("res://scripts/doudizhu/dark_match.gd")
const Rules=Match.Rules
const Card=preload("res://scripts/doudizhu/dark_card.gd")
const Names=["新手","中级","老手","顶富"]
var session
var tier:=0
var game=Match.new()
var names:=["我"]
var chosen:=[]
var selection:=0
var layer:Control
var action:Button
var detail:Label
var chooser:Control
var drag_start:=-1
var drag_end:=-1
var prior:=[]
var carried:=[[],[],[],[]]
const MONEY=preload("res://assets/ui/currency_cash_v2.png")

func cash_icon(parent:Control,at:Vector2):
	var icon:=TextureRect.new()
	icon.texture=MONEY
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size=Vector2(42,42)
	icon.position=at-icon.size*.5
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)

func net_color(amount:int)->Color:
	return Color("66ff9b") if amount>0 else (Color("ff6060") if amount<0 else CREAM)

var modal:Control
var started:=false
var locked:=false
var history:=[]

const LOUNGE=preload("res://assets/doudizhu/dark_lounge.png")
const DECO=preload("res://assets/doudizhu/dark_deco.png")
const SLICES=[Rect2(20,78,1212,249),Rect2(20,358,1212,256),Rect2(20,642,1212,255),Rect2(10,923,1234,264)]
var skins:=[]
var night:=false

func decorate(which:int,r:Rect2):
	var box:=TextureRect.new()
	box.texture=skins[which]
	box.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	place(box,"Deco",r,layer)
	return box

func salon(environment:TextureRect,bg:TextureRect,look:Dictionary):
	for part in SLICES:
		var tex:=AtlasTexture.new()
		tex.atlas=DECO
		tex.region=part
		tex.filter_clip=true
		skins.append(tex)
	preload("res://scripts/ddz_salon.gd").apply_layers(session,environment,bg,look.felt.equipped,look.vista.equipped)
	night=look.felt.equipped==0 and look.vista.equipped==0
	if not night:return
	environment.hide()
	var room:=TextureRect.new()
	room.texture=LOUNGE
	room.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	place(room,"Shanghai",Rect2(0,-.057,1,1.057))
	stage.move_child(room,bg.get_index())
	bg.texture=LOUNGE
	bg.anchor_left=0
	bg.anchor_right=1
	bg.anchor_top=-.057
	var mask:=ShaderMaterial.new()
	mask.shader=Shader.new()
	mask.shader.code="""
shader_type canvas_item;
void fragment(){
	float dx=max(abs(UV.x-.5)-.314,0.)/.186;
	float rail=.301+.057*dx*dx;
	COLOR.a*=smoothstep(rail-.001,rail+.001,UV.y);
}
"""
	bg.material=mask
	# 近侧桌沿沿同一张桌面的皮革与黄铜取样，让座椅留在桌外。
	var rail:=TextureRect.new()
	rail.texture=LOUNGE
	rail.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	place(rail,"NearRail",Rect2(0,.61,.34,.39))
	var edge:=ShaderMaterial.new()
	edge.shader=Shader.new()
	edge.shader.code="""
shader_type canvas_item;
void fragment(){
	float x=UV.x;
	float y=UV.y;
	float gap=(.51*y*y+.08*y-.072-x)*568.;
	float alpha=smoothstep(-16.,1.,gap);
	vec3 wood=texture(TEXTURE,vec2(.31+y*.3,.309+clamp(gap,0.,47.)*.00099)).rgb;
	vec3 shadow=vec3(.035,.017,.019)+.023*y;
	vec3 lit=mix(wood,shadow,smoothstep(42.,51.,gap));
	COLOR=vec4(mix(shadow,lit,smoothstep(-3.,3.,gap)),alpha);
}
"""
	rail.material=edge

func _ready():
	stage=Control.new()
	stage.size=BASE
	add_child(stage)
	var bg:=TextureRect.new()
	bg.texture=preload("res://assets/doudizhu/waterfront_table_v7.png")
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var environment:=preload("res://scripts/identity_room.gd").new()
	place(environment,"Environment",Rect2(0,0,1,1))
	place(bg,"Table",Rect2(-.051,-.35,1,1.35))
	bg.stretch_mode=TextureRect.STRETCH_SCALE
	salon(environment,bg,session.shop_inventory)
	resized.connect(fit_safe_area)
	fit_safe_area()
	reset()

func reset():
	game=Match.new()
	game.bind_wallet(session,tier)
	names=["我"]
	for key in game.keys:names.append(Match.NPC.nickname(key))
	history.clear()
	carried=[[],[],[],[]]
	build_cast()
	started=false
	draw_round()

func text_line(s:String,r:Rect2,fs:=26,color:=Color("fff0cb")) -> Label:
	var l:=label(s,r,fs,color)
	l.reparent(layer,false)
	l.add_theme_constant_override("outline_size",5)
	l.add_theme_color_override("font_outline_color",Color("170e22be"))
	return l

const Seats=preload("res://scripts/ddz_seats.gd")
const Gesture=preload("res://scripts/ddz_gesture.gd")
var rigs:=[]
var cast:Control
var eye:ImageTexture

func build_cast():
	if cast:cast.queue_free()
	cast=Control.new()
	place(cast,"Cast",Rect2(0,0,1,1))
	stage.move_child(cast,stage.get_node("Table").get_index())
	rigs.clear()
	var role:=int(session.selected_character)
	var seats:=[Seats.near_rect(role),Rect2(49,99,230,314),Rect2(714,3,217,296),Rect2(1393,99,230,314)]
	if night:seats=[Seats.near_rect(role),Rect2(35,65,248,303),Rect2(720,9,226,292),Rect2(1389,65,248,303)]
	for i in 4:
		var socket:=Control.new()
		socket.position=seats[i].position
		socket.size=seats[i].size
		socket.mouse_filter=Control.MOUSE_FILTER_IGNORE
		(cast if i else stage).add_child(socket)
		if i==0:
			if stage.has_node("Near"):stage.get_node("Near").free()
			socket.name="Near"
		var actor:=TextureRect.new()
		actor.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		actor.texture=Seats.player(role) if i==0 else Seats.opponent(Match.NPC.avatar(game.keys[i-1]))
		actor.flip_h=i==3
		place(actor,"Actor",Rect2(0,0,1,1),socket)
		var rig:=Gesture.new()
		rig.bind(actor,[0,1,1,2][i])
		rigs.append(rig)

func mark_eye(card:Button,w:float):
	if not eye:
		var image:=Image.new()
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="60"><path d="M2 30 Q48 -26 94 30 Q48 86 2 30" fill="#5164dd" stroke="white" stroke-width="3"/><circle cx="48" cy="30" r="19" fill="#92ecff" stroke="white" stroke-width="3"/><circle cx="48" cy="30" r="13" fill="#25328b"/><circle cx="53" cy="24" r="6" fill="white"/></svg>')
		eye=ImageTexture.create_from_image(image)
	var icon:=TextureRect.new()
	icon.texture=eye
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.size=Vector2(w,w*.625)
	icon.position=Vector2(3,card.size.y-icon.size.y-4)
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(icon)

func btn(s:String,r:Rect2,cb:Callable) -> Button:
	var b:=small_button(s,r,cb,layer)
	var primary:=r.size.x>.14
	var main:=s in ["提示","出  牌"]
	var aux:=s in ["全选","重选"]
	if r.position.y<.1:b.self_modulate=Color(.95,.95,.95,.91)
	for state in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var skin:=StyleBoxTexture.new()
		skin.texture=skins[1 if primary else 2]
		if main:skin.texture=preload("res://assets/doudizhu/button_blue_v1.png") if s=="提示" else preload("res://assets/doudizhu/button_orange_v1.png")
		skin.modulate_color={"pressed":Color("ccc5bc"),"hover":Color(1.15,1.15,1.15),"disabled":Color(.62,.65,.63,.78),"focus":Color.TRANSPARENT}.get(state,Color.WHITE)
		b.add_theme_stylebox_override(state,skin)
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color"]:
		b.add_theme_color_override(mode,Color("47250e") if primary else Color("fff2cb"))
	b.add_theme_constant_override("outline_size",0)
	b.add_theme_font_size_override("font_size",32 if primary or s=="提示" else 24)
	if main:
		for mode in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
			b.add_theme_color_override(mode,Color.WHITE)
		b.add_theme_constant_override("outline_size",5)
		b.add_theme_color_override("font_outline_color",Color("73411a") if primary else Color("1b4781"))
		b.add_theme_font_size_override("font_size",36)
	elif aux:
		b.self_modulate=Color(1,1,1,.84)
	return b

func small_card(id:int,pos:Vector2,h:float,width:float,open:bool,parent:Control)->Card:
	var c:=Card.new()
	c.size=Vector2(h*.69,h)
	c.position=pos
	c.face_down=id<0
	c.card_id=maxi(0,id)
	c.exposed_width=width
	c.compact=true
	c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	if open:mark_eye(c,minf(width-5,32))
	return c

func opponent(i:int):
	var center:Vector2=[Vector2.ZERO,Vector2(151,417),Vector2(1036,115),Vector2(1521,417)][i]
	if night:center=[Vector2.ZERO,Vector2(161,347),Vector2(1090,138),Vector2(1511,347)][i]
	var x:=center.x/BASE.x
	var y:=center.y/BASE.y
	decorate(0,Rect2(x-.083,y-.043,.166,.085))
	text_line(names[i],Rect2(x-.071,y-.037,.142,.041),27)
	var wallet:=text_line("¥ %d"%game.bank[i],Rect2(x-.049,y-.002,.115,.04),24,GOLD)
	wallet.name="Cash%d"%i
	cash_icon(wallet,Vector2(2,18))
	if not started:return
	var hand:Array=game.hands[i]
	var faces:Array=game.shown[i].filter(func(id):return id in hand)
	var n:=hand.size()
	var count_text:="已出完" if n==0 else "%d张"%n
	text_line(count_text if game.bank[i] else "已破产",Rect2(x-.06,y+.044,.12,.037),24).name="Count%d"%i
	var hidden:=n-faces.size()
	var gap:=minf(7.,60./maxi(1,hidden))
	var left:=center.x-(62.+gap*maxi(0,hidden-int(faces.is_empty()))+35.*maxi(0,faces.size()-1))*.5
	for j in n:
		var id:int=faces[j-hidden] if j>=hidden else -1
		var dx:=minf(j,hidden)*gap+maxi(0,j-hidden)*35.
		var c:=small_card(id,Vector2(left+dx,center.y+80),90,35,id>=0,layer)
		c.name="Stack%d_%d"%[i,j]
		if id<0:
			var rim:=StyleBoxFlat.new()
			rim.draw_center=false
			rim.set_corner_radius_all(4)
			rim.set_border_width_all(2)
			rim.border_color=Color("ddd9c6")
			var frame:=Panel.new()
			frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
			frame.size=c.size
			frame.add_theme_stylebox_override("panel",rim)
			c.add_child(frame)
		c.set_meta("seat",i)
		c.set_meta("kept",j<carried[i].size())

func sheet(r:Rect2):
	var box:=panel(r,22,Color("321c26eb"))
	box.reparent(layer,false)

func draw_round():
	if layer:
		stage.remove_child(layer)
		layer.queue_free()
	layer=Control.new()
	place(layer,"DarkRound",Rect2(0,0,1,1))
	chosen=[]
	selection=0
	locked=false
	btn("返回场次",Rect2(.018,.022,.104,.059),leave)
	btn("规则倍率",Rect2(.876,.022,.106,.059),rules)
	btn("流水",Rect2(.704,.022,.072,.059),ledger)
	decorate(3,Rect2(.185,.022,.207,.081))
	text_line("暗牌  ·  第%d/5轮"%game.round_no,Rect2(.185,.025,.207,.07),32)
	text_line("%s场    底分 %d    轮限 %d"%[Names[tier],Match.UNIT[tier],Match.LIMIT[tier]],Rect2(.174,.104,.23,.045),24,GOLD)
	for i in range(1,4):opponent(i)
	if not started:
		decorate(3,Rect2(.312,.365,.376,.114))
		text_line("四人暗牌  ·  各自为战",Rect2(.26,.39,.48,.07),36,GOLD)
		text_line("两副牌  /  五轮比拼  /  每轮立即结算现金\n两张明牌公开，留牌带到下一轮",Rect2(.26,.474,.48,.13),24)
		action=btn("开始游戏",Rect2(.416,.692,.168,.085),begin)
		# 空桌预热牌面与光效，避免结算时才编译。
		var warm:=Control.new()
		warm.mouse_filter=Control.MOUSE_FILTER_IGNORE
		warm.position=Vector2(830,600)
		warm.modulate.a=.008
		layer.add_child(warm)
		aura(warm,100.,Color.WHITE,0)
		small_card(0,Vector2.ZERO,104,32,false,warm)
		warm.create_tween().tween_callback(warm.queue_free).set_delay(.18)
	elif game.revealed:results()
	elif game.bank[0]==0:
		action=btn("观战本轮",Rect2(.41,.62,.18,.08),submit)
	else:hand()
	if started and not game.revealed:
		director=Director.new()
		layer.add_child(director)
		director.intro(self)
	decorate(0,Rect2(.16,.922,.224,.074))
	var wallet:=text_line("我的现金   ¥ %d"%session.cash_balance,Rect2(.19,.927,.187,.059),23,GOLD)
	wallet.name="Cash0"
	cash_icon(wallet,Vector2(7,27))
	if not game.finished:
		var total:=text_line("本局净额   %+d"%(game.bank[0]-game.initial),Rect2(.411,.921,.264,.07),24,net_color(game.bank[0]-game.initial))
		total.name="Total"
		cash_icon(total,Vector2(95,33))
	if game.revealed:director.balances(-1.)
	Motion.arrive(layer,Vector2(0,7))

func cue(key:String,db:=-8.):
	var player=get_tree().get_first_node_in_group("casino_audio")
	if not player:return
	player.play_dark_effect(key,db)

func begin():
	if started:return
	started=true
	draw_round()

var display_font:FontVariation

func emphasis(label_node:Label,outline:Color):
	if not display_font:
		display_font=FontVariation.new()
		display_font.base_font=preload("res://assets/NotoSerifCJKsc-SemiBold.otf")
		display_font.variation_embolden=1.05
		display_font.variation_transform=Transform2D(Vector2.RIGHT,Vector2(-.11,1),Vector2.ZERO)
	label_node.add_theme_font_override("font",display_font)
	label_node.add_theme_color_override("font_outline_color",outline)
	label_node.add_theme_constant_override("outline_size",8)
	label_node.add_theme_color_override("font_shadow_color",Color("260e0af0"))
	label_node.add_theme_constant_override("shadow_outline_size",6)
	label_node.add_theme_constant_override("shadow_offset_y",4)
	label_node.autowrap_mode=TextServer.AUTOWRAP_OFF

const PICK_Y:=637.
const HAND_SIZE:=Vector2(140,202)
var origins:={}
func hand():
	origins.clear()
	drag_start=-1
	chooser=null
	detail=text_line("",Rect2(.19,.435,.62,.076),37,Color("ffe795"))
	emphasis(detail,Color("6a290f"))
	btn("提示",Rect2(.329,.529,.153,.093),hint)
	action=btn("出  牌",Rect2(.518,.529,.153,.093),submit)
	btn("全选",Rect2(.787,.924,.087,.066),func():chosen=game.hands[0].duplicate();selection=0;update();offer())
	btn("重选",Rect2(.886,.924,.087,.066),func():chosen=[];selection=0;update())
	for child in layer.get_children():
		if child==detail or (child is Button and child.position.y>400):
			child.set_meta("deal_ui",true)
	var count:int=game.hands[0].size()
	var step:=minf(64.,832./maxi(1,count-1))
	var x:float=maxf(256.,(BASE.x-HAND_SIZE.x-step*(count-1))*.5)
	for id in game.hands[0]:
		var card:=Card.new()
		card.card_id=id
		card.position=Vector2(x,PICK_Y)
		card.size=HAND_SIZE
		card.exposed_width=step
		card.last_card=id==game.hands[0].back()
		card.name="Pick%d"%id
		layer.add_child(card)
		if id in game.shown[0]:mark_eye(card,step*.76)
		card.set_meta("seat",0)
		card.set_meta("kept",id in carried[0])
		card.gui_input.connect(card_input.bind(card,game.hands[0].find(id)))
		x+=step
	update()

func toggle(id:int):
	rigs[0].cue("look")
	if id in chosen:chosen.erase(id)
	else:chosen.append(id)
	selection=0
	update()

func hint():
	var advice:=game.advise(game.hands[0],0)
	chosen=advice.cards
	selection=Rules.choices(chosen).find(advice.shape)
	update()

# 从按下时的选择重算连续区间，折返恢复，快滑不漏牌。
func card_input(event:InputEvent,card:Control,index:int):
	if locked or is_instance_valid(modal) or (director.round_intro and not director.done):return
	if event is InputEventMouseMotion and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):return
	var tap:=event is InputEventMouseButton or event is InputEventScreenTouch
	if event is InputEventMouseButton and event.button_index!=MOUSE_BUTTON_LEFT:return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.index!=0:return
	elif not tap and not event is InputEventMouseMotion:return
	if tap and event.pressed:
		if drag_start>=0:return
		drag_start=index
		drag_end=-1
		prior=chosen.duplicate()
		rigs[0].cue("look")
	if drag_start<0:return
	card.accept_event()
	var ids:Array=game.hands[0]
	var first=layer.get_node("Pick%d"%ids[0])
	var x:float=card.position.x+event.position.x
	var current:=clampi(floori((x-first.position.x)/first.exposed_width),0,ids.size()-1)
	if drag_end>=0 and abs(current-drag_end)==1 and not tap:
		var boundary:float=first.position.x+maxi(current,drag_end)*first.exposed_width
		if absf(x-boundary)<4.:return
	if current!=drag_end:
		drag_end=current
		cue("stand")
		chosen=prior.duplicate()
		var add:bool=ids[drag_start] not in prior
		for j in range(mini(current,drag_start),maxi(current,drag_start)+1):
			if add and ids[j] not in chosen:chosen.append(ids[j])
			if not add:chosen.erase(ids[j])
		selection=0
		update()
	if tap and not event.pressed:
		drag_start=-1
		offer()

func offer():
	var options:=Rules.choices(chosen)
	if options.size()<2:return
	chooser=Control.new()
	chooser.name="Choices"
	layer.add_child(chooser)
	var width:=minf(422.,1068./options.size())
	chooser.scale=Vector2(.79,.79)
	chooser.position=Vector2(836.-width*options.size()*.395,330)
	chooser.create_tween().tween_property(chooser,"position:y",326.,.19).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	detail.hide()
	for i in options.size():
		var shape:Dictionary=options[i]
		var parts:=ordered({"cards":chosen}.merged(shape))
		var ids:Array=parts[0]+parts[1]
		var slot:=Button.new()
		slot.position=Vector2(width*i+5,0)
		slot.size=Vector2(width-10,197)
		slot.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		for mode in ["normal","hover","pressed","focus"]:
			var skin:=StyleBoxFlat.new()
			skin.bg_color=Color("102832") if mode=="normal" else Color("22504a")
			skin.border_color=GOLD
			skin.set_border_width_all(2)
			skin.set_corner_radius_all(17)
			skin.shadow_size=6
			slot.add_theme_stylebox_override(mode,skin)
		chooser.add_child(slot)
		var title:=text_line("%s   ×%d"%[kind_name(shape),shape.mult],Rect2(),30,GOLD)
		title.reparent(slot,false)
		title.size=Vector2(width-10,60)
		title.add_theme_font_size_override("font_size",33)
		var gap:=minf(44.,(width-118.)/maxi(1,ids.size()-1))
		var left:=(width-10.-82.8-gap*(ids.size()-1))*.5
		for j in ids.size():
			var preview:=small_card(ids[j],Vector2(left+j*gap,60),120,gap,false,slot)
			if j>=parts[0].size():preview.self_modulate=Color("b7b9c2")
		slot.pressed.connect(choose.bind(i))
	action.disabled=true

func choose(index:int):
	cue("land")
	selection=index
	update()

func kind_name(p:Dictionary)->String:
	if p.group<3 and p.length>Rules.MIN_RUN[p.group]:
		var lengths:=["","","二","三","四","五","六","七","八","九","十","十一","十二"]
		return lengths[p.length]+p.title
	return p.title

func update():
	var options:=Rules.choices(chosen)
	action.disabled=chosen.is_empty()
	if is_instance_valid(chooser):
		chooser.hide()
		chooser.queue_free()
		chooser=null
	detail.show()
	detail.text="" if chosen.is_empty() else "%s  ·  %d 分 ×%d"%[kind_name(options[selection]),Rules.points(chosen),options[selection].mult]
	var extras:Array=[] if chosen.is_empty() else ordered({"cards":chosen}.merged(options[selection]))[1]
	for id in game.hands[0]:
		var card=layer.get_node("Pick%d"%id)
		var selected:bool=id in chosen
		var changed:bool=card.raised!=selected
		card.raised=selected
		card.self_modulate=Color("d6d3dd") if id in extras else Color.WHITE
		if changed:
			Motion.tween(card,"dark_pick").tween_property(card,"position:y",PICK_Y-25. if selected else PICK_Y,.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func submit():
	if is_instance_valid(chooser) or drag_start>=0 or locked or not started or game.paid_round==game.round_no:return
	locked=true
	if not game.revealed:
		for id in game.hands[0]:
			origins[id]=layer.get_node("Pick%d"%id).position
		if game.bank[0]==0:game.spectator_round()
		elif not game.play(chosen,selection):
			locked=false
			return
	if not game.commit_round(session):
		locked=false
		notice_requested.emit("本轮未入账，请重新提交")
		for child in layer.get_children():
			if child is BaseButton and child!=action and child.position.y>400:child.disabled=true
		action.text="重试结算"
		return
	var lines:=[]
	for row in game.records:
		if row[2]>0:lines.append("%s → %s   ¥%d%s"%[names[row[0]],names[row[1]],row[2],"    暴击 ×%d"%row[3] if row[3] else ""])
	history.append("第 %d 轮    我的净额 %+d\n"%[game.round_no,game.changes[0]]+"\n".join(lines))
	draw_round()

# 将参与比较的主牌提前，附带牌仍然计分。
func ordered(p:Dictionary)->Array:
	var rest:Array=p.cards.duplicate()
	var main:=[]
	for r in range(p.rank,p.rank-(p.length if p.group<3 else 1),-1):
		var count:=0
		for id in p.cards:
			var rank:=Rules.Cards.rank_of(id)
			if (rank==r or (r==0 and rank>=16)) and (p.group==3 or count<=p.group):
				main.append(id)
				rest.erase(id)
				count+=1
	return [main,rest]

# 以牌组的实际宽度计算光沿，四类牌使用不同的流速和焰色。
const AURA = """
shader_type canvas_item;
uniform vec2 extent;
uniform vec4 tint : source_color;
uniform float kind;
float hash(vec2 v){
	vec3 p=fract(v.xyx*.1031);
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float field(vec2 v){
	vec2 a=floor(v),t=fract(v);
	t=t*t*(3.-2.*t);
	return mix(mix(hash(a),hash(a+vec2(1,0)),t.x),mix(hash(a+vec2(0,1)),hash(a+1.),t.x),t.y);
}
void fragment(){
	vec2 p=(UV-.5)*extent;
	vec2 q=abs(p)-extent*.5+vec2(61.,55.);
	float d=length(max(q,vec2(0)))+min(max(q.x,q.y),0.)-5.;
	vec2 u=p*vec2(.071,.053)+vec2(TIME*(1.-kind),TIME*(2.+kind));
	float n=field(u)*.65+field(u*2.27)*.35;
	float dist=max(d,0.);
	float rim=exp(-dist*.077);
	vec3 hot=vec3(1.,.95,.58);
	vec3 base=tint.rgb;
	float light=rim;
	if(kind<.5){
		float sweep=pow(max(0.,cos(p.x*.037+TIME*3.)),12.);
		base=vec3(.015,.53,1.);
		hot=vec3(.76,1.,1.);
		light=rim*(.92+sweep)+smoothstep(.48,.76,n)*exp(-dist*.043);
	}else if(kind<1.5){
		base=vec3(.46,.12,.025);
		light=exp(-dist*.048)*(.8+.4*n);
		rim*=smoothstep(.36,.72,n);
	}else{
		vec2 flow=vec2(p.x*.05,p.y*.031+TIME*2.7);
		flow.x+=.65*field(flow+TIME*.74);
		float flame=field(flow)*.68+n*.32-dist/(p.y<0.?62.:28.);
		base=kind<2.5?vec3(1.,.14,.005):vec3(.86,.09,.51);
		light=.58*max(rim,smoothstep(.04,.3,flame));
		rim=max(rim,smoothstep(.21,.64,flame));
	}
	if(kind>2.5){
		float turbulence=field(u*.73)+.44*field(u*1.79);
		float filament=abs(dist-6.-(turbulence-.7)*28.);
		float flare=exp(-filament*.69)*smoothstep(.48,.89,n);
		base=vec3(.32,.025,.84);
		hot=vec3(.68,.15,1.);
		rim=exp(-dist*.084);
		light=exp(-dist*.055)+flare;
		base+=vec3(.95,.88,1.)*flare;
		hot+=vec3(.7,.96,1.)*flare;
	}
	COLOR=vec4(mix(base,hot,clamp(rim,0.,1.)),clamp(light,0.,1.)*(1.-smoothstep(36.,48.,dist)));
}
"""
var aura_shader:Shader
func aura(row:Control,w:float,shade:Color,group:int):
	if not aura_shader:
		aura_shader=Shader.new()
		aura_shader.code=AURA
	var halo:=ColorRect.new()
	halo.size=Vector2(w+112,210)
	halo.position=-halo.size*.5
	halo.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat:=ShaderMaterial.new()
	mat.shader=aura_shader
	mat.set_shader_parameter("extent",halo.size)
	mat.set_shader_parameter("kind",float(group))
	mat.set_shader_parameter("tint",shade)
	halo.material=mat
	halo.name="Glow"
	row.add_child(halo)
	halo.create_tween().tween_property(halo,"modulate:a",1.,.22).from(0.).set_delay(.12)

const Director=preload("res://scripts/doudizhu/dark_director.gd")
var director:Node2D
func spread(i:int,rows:Dictionary):
	var p:Dictionary=game.plays[i]
	if p.is_empty():return
	var center:Vector2=Director.AT[i]
	var shade:Color=[Color("60daff"),Color("ffbd51"),Color("ff7043"),Color("ef67ff")][p.group]
	var sets:=ordered(p)
	var ids:Array=sets[0]+sets[1]
	var gap:=minf(41.,(310. if i in [1,3] else 332.)/maxi(1,ids.size()-1))
	var w:float=75.9+gap*(ids.size()-1)
	var row:=Control.new()
	row.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layer.add_child(row)
	row.position=center
	var collected:=false
	for record in game.records:
		if record[1]==i and record[2]>0:collected=true
	rows[i]=row
	aura(row,w,shade,p.group)
	var fx:=preload("res://scripts/doudizhu/dark_elements.gd").new()
	fx.name="Elements"
	fx.vertical_seat=i in [0,2]
	fx.setup(w,p.group,collected,false,false,Vector2.ZERO)
	row.add_child(fx)
	for j in ids.size():
		var c:=small_card(ids[j],Vector2(-w*.5+j*gap,-55),110,gap,ids[j] in game.shown[i],row)
		c.z_index=1
		c.last_card=j==ids.size()-1
		if j>=sets[0].size():c.self_modulate=Color("cdced9")
		var dest:=c.position
		var fan:=c.create_tween().set_parallel()
		if i==0 and origins.has(ids[j]):
			fan.tween_property(c,"position",dest,.26).from(origins[ids[j]]-center).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			fan.tween_property(c,"scale",Vector2.ONE,.26).from(HAND_SIZE/c.size).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			c.pivot_offset=c.size*.5
			fan.tween_property(c,"position",dest,.28).from(-c.size*.5).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			fan.tween_property(c,"scale:x",1.,.16).from(.035).set_delay(j*.009).set_trans(Tween.TRANS_SINE)
	var title:=kind_name(p)
	var badge:=text_line(title,Rect2(),44,[Color("9ef4ff"),Color("ffe895"),Color("ffdf5c"),Color("ffd5ff")][p.group])
	badge.reparent(row,false)
	badge.name="Kind"
	badge.position=Vector2(-224,-126)
	badge.size=Vector2(448,60)
	emphasis(badge,[Color("163975"),Color("612103"),Color("931c00"),Color("481163")][p.group])
	# 暖金边与冷暖字心分层，不改变共享字体。
	var rim:=badge.duplicate() as Label
	rim.name="Edge"
	rim.add_theme_color_override("font_outline_color",Color("321920"))
	rim.add_theme_constant_override("outline_size",12)
	rim.position=Vector2(0,2)
	rim.show_behind_parent=true
	badge.add_child(rim)
	badge.add_theme_color_override("font_outline_color",Color("fff5c0"))
	badge.add_theme_constant_override("outline_size",7)
	badge.add_theme_color_override("font_color",[Color("1768cd"),Color("943307"),Color("ca2507"),Color("92217c")][p.group])
	badge.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	badge.pivot_offset=badge.size*.5
	badge.scale=Vector2(.58,.58)
	badge.create_tween().tween_property(badge,"modulate:a",1.,.12).from(0.).set_delay(.12)
	badge.create_tween().tween_property(badge,"scale",Vector2.ONE,.29).set_delay(.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var gain:=text_line("%+d"%game.changes[i],Rect2(),32,net_color(game.changes[i]))
	gain.reparent(row,false)
	gain.position=Vector2(-94,82)
	cash_icon(gain,Vector2(17,20))
	gain.name="Net"
	gain.hide()
	gain.size=Vector2(240,41)
	row.position=center

func results():
	var rows:={}
	for i in 4:spread(i,rows)
	var n:int=game.hands[0].size()
	if n:
		var step:=minf(41.,363./maxi(1,n-1))
		var start:=1375.-(step*(n-1)+75.9)*.5
		text_line("留牌  %d 张"%n,Rect2(.758,.683,.19,.045),25,GOLD).name="CarryTitle"
		for j in n:
			var id:int=game.hands[0][j]
			var c:=small_card(id,Vector2(start+j*step,Director.AT[0].y-55),110,step,id in game.shown[0],layer)
			c.name="Carry%d"%id
			c.last_card=j==n-1
			if origins.has(id):
				var fly:=c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				fly.tween_property(c,"position",c.position,.26).from(origins[id])
				fly.tween_property(c,"scale",Vector2.ONE,.26).from(HAND_SIZE/c.size)
	if game.finished:
		var summary:=Control.new()
		place(summary,"Summary",Rect2(0,0,1,1),layer)
		for j in 2:
			var delta_cash:int=game.changes[0] if j==0 else game.bank[0]-game.initial
			var amount:=text_line(("本轮 %+d" if j==0 else "全局 %+d")%delta_cash,Rect2(.392+j*.19,.921,.175,.07),25,net_color(delta_cash))
			amount.reparent(summary,false)
			cash_icon(amount,Vector2(20,33))
		summary.hide()
	action=null
	if game.finished:action=btn("再来一局",Rect2(.786,.882,.18,.087),advance)
	director=Director.new()
	layer.add_child(director)
	director.play(self,rows)

var collecting:=false
func advance():
	if is_instance_valid(director) and not director.done:
		return
	if not game.revealed:return
	if is_instance_valid(modal) and not game.finished:
		layer.create_tween().tween_interval(.2).finished.connect(advance)
		return
	if game.finished:
		if session.cash_balance<Match.MINIMUM[tier]:
			notice_requested.emit("现金不足，请返回其他场次")
			return
		reset()
	else:
		if game.paid_round!=game.round_no or collecting:return
		collecting=true
		cue("collect")
		var collect:=layer.create_tween().set_parallel()
		for row in director.rows.values():
			collect.tween_property(row,"position",Vector2(836,450),.43).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			collect.tween_property(row,"scale",Vector2(.12,.12),.43)
			collect.tween_property(row,"modulate:a",0.,.21).set_delay(.22)
		# 收走已出的牌时，余牌向下轮手牌的起点靠拢。
		var next_count:int=Match.TARGETS[game.round_no]
		var start_x:float=(BASE.x-HAND_SIZE.x-64.*(next_count-1))*.5
		for j in game.hands[0].size():
			var kept=layer.get_node("Carry%d"%game.hands[0][j])
			collect.tween_property(kept,"position",Vector2(start_x+j*64.,PICK_Y),.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			collect.tween_property(kept,"scale",HAND_SIZE/kept.size,.44)
		if layer.has_node("CarryTitle"):layer.get_node("CarryTitle").hide()
		collect.chain().tween_interval(.2)
		collect.tween_callback(next_deal)

func next_deal():
	collecting=false
	carried=game.hands.duplicate(true)
	game.deal()
	draw_round()

func rules():
	popup("暗牌规则  ·  现金逐轮结算","每轮补至 6 / 8 / 10 / 12 / 14 张，保留余牌。牌堆不足时洗回弃牌。\n选任意张，按一种主牌型参赛，普通牌 1 分，王 5 分。\n有炸弹只比炸弹，否则依次比三带类、对子类、单牌类。\n飞机、连对、顺子均 ×20，分别至少 2 / 3 / 5 组，不含 2 和王。\n三带 ×4、对子 ×3、单牌 ×2。连续牌先比长度，再比点数。\n四至八星炸 ×10 / 20 / 30 / 50 / 60，两至四王炸 ×15 / 40 / 100。\n每类赢家向其他人收取底分 × 牌分 × 牌型倍率，并列互免。\n同类败者被暴击，计入全部被暴击者牌分，再乘 5 × 被暴击人数。\n本场每人每轮最多支付 %d 现金，余额不足按余额，三家破产提前结束。"%Match.LIMIT[tier])

func ledger():
	popup("现金流水","还没有已结算的轮次" if history.is_empty() else "\n\n".join(history))

func popup(title:String,body:String):
	if is_instance_valid(modal):return
	modal=Control.new()
	modal.z_index=25
	place(modal,"DarkPopup",Rect2(0,0,1,1))
	modal.mouse_filter=Control.MOUSE_FILTER_STOP
	var back:=panel(Rect2(.166,.115,.668,.77),22,Color("351c22ff"))
	back.reparent(modal,false)
	var head:=label(title,Rect2(.2,.145,.6,.075),32,GOLD)
	head.reparent(modal,false)
	var scroll:=ScrollContainer.new()
	place(scroll,"Details",Rect2(.2,.246,.6,.51),modal)
	scroll.mouse_filter=Control.MOUSE_FILTER_STOP
	var info:=Label.new()
	info.text=body
	info.add_theme_font_override("font",font)
	info.add_theme_font_size_override("font_size",23)
	info.add_theme_constant_override("line_spacing",12)
	info.custom_minimum_size.x=960
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(info)
	small_button("关闭",Rect2(.44,.788,.12,.062),leave,modal)

func leave():
	if is_instance_valid(modal):
		modal.queue_free()
		modal=null
	else:leave_requested.emit()
