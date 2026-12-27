extends RefCounted

# x: seconds in flight, y: apex above the chord, z: spin, w: per-group delay.
static func profile(pattern:String) -> Vector4:
	match pattern:
		"pair": return Vector4(.235,42.,.13,.026)
		"triple","triple_single","triple_pair": return Vector4(.205,29.,.065,.012)
		"straight": return Vector4(.22,43.,.11,.029)
		"pair_chain": return Vector4(.225,40.,.095,.046)
		"airplane_single","airplane_pair","triple_chain": return Vector4(.30,76.,.09,.054)
		"bomb": return Vector4(.205,68.,.04,.004)
		"rocket": return Vector4(.27,96.,.19,.015)
		"four_two_single","four_two_pair": return Vector4(.215,36.,.055,.009)
	return Vector4(.245,56.,.23,.018)

static func group_size(pattern:String) -> int:
	match pattern:
		"pair_chain": return 2
		"airplane_single","airplane_pair","triple_chain": return 3
		"bomb": return 8
	return 1

static func flight(host,card,dest:Vector2,pattern:String,index:int,total:int) -> void:
	var spec:=profile(pattern)
	var group:=group_size(pattern)
	var wave:=floori(float(index)/group)
	var cadence:=minf(spec.w,.225/maxi(1,ceili(float(total)/group)-1))
	var delay:=.025+wave*cadence
	var heavy:=pattern in ["bomb","rocket","triple","triple_pair","triple_single"]
	var final_scale:Vector2=card.scale
	var origin:Vector2=card.position
	var dir:=1. if dest.x>=origin.x else -1.
	var spin:=spec.z*dir
	if pattern in ["rocket","pair"]: spin*=1. if index%2==0 else -1.
	card.scale=final_scale*.46
	card.hide()
	var tween:Tween=card.create_tween()
	host.track_motion(tween)
	tween.tween_interval(delay)
	tween.tween_callback(card.show)
	tween.tween_method(func(t:float):
		var k:=t*t*(3.-2.*t)
		var arc:=4.*t*(1.-t)
		var rise:=arc*(.55+.86*t) if heavy else arc
		card.scale=final_scale*(.46+.54*k+rise*.24)
		card.rotation=spin*sin(PI*t)
		var half:Vector2=card.size*.5
		var center:=origin.lerp(dest+half*final_scale,k)-Vector2(0,spec.y*rise)
		card.position=center-(half*card.scale).rotated(card.rotation),0.,1.,spec.x)
	tween.tween_callback(func():
		card.position=dest
		card.rotation=0.
		card.scale=final_scale
		if index==0 or (index%group==0 and wave%3==0 and wave>0): host.sound("land"))
	var bounce:=3.6 if heavy else 1.6
	tween.tween_method(func(t:float):
		card.position.y=dest.y-bounce*4.*t*(1.-t),0.,1.,.074)

static func arc(card,start:Vector2,end:Vector2,t:float,spin:float,height:float) -> void:
	var lift:=4.*t*(1.-t)
	card.rotation=spin*lift
	var center:Vector2=card.size*.5
	card.position=start.lerp(end,1.-(1.-t)*(1.-t))-Vector2(0,height*lift)+center-center.rotated(card.rotation)

static func gather(host,card,delay:float,duration:float) -> void:
	var start:Vector2=card.position
	var initial:Vector2=card.scale
	var turn:=signf(836.-start.x)*.26
	var tween:Tween=card.create_tween()
	host.track_motion(tween)
	tween.tween_interval(delay)
	tween.tween_method(func(t:float):
		var k:=t*t
		card.scale=initial.lerp(Vector2.ONE*.25,k)
		card.rotation=turn*sin(PI*t)
		card.position=start.lerp(Vector2(820,410),k)-Vector2(0,30.*sin(PI*t))
		card.modulate.a=1.-smoothstep(.65,1.,t),0.,1.,duration)
	tween.tween_callback(card.queue_free)
