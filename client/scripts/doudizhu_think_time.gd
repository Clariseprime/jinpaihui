extends RefCounted

const TIERS := ["新手","中级","老手","顶富"]
const RANGES := {
	"auction":[Vector2(0.7,2.8),Vector2(0.9,3.1),Vector2(1.0,3.7),Vector2(1.0,4.2)],
	"double":[Vector2(0.8,2.5),Vector2(1.0,3.0),Vector2(1.1,3.7),Vector2(1.2,4.3)],
	"play":[Vector2(0.5,3.2),Vector2(0.6,3.6),Vector2(0.5,4.2),Vector2(0.4,4.8)]
}

static func estimate(stage: String, tier: String, observation: Dictionary, decision: Dictionary, allow_long: bool, identity:int=0) -> float:
	var seat:=int(observation.get("viewer_seat",0))
	var level:=maxi(0,TIERS.find(tier))
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([observation.get("round_id",""),observation.get("revision",0),seat,stage])
	var limits: Vector2=RANGES[stage][level]
	var personality:=0.12 if seat==1 else -0.07
	var profile:Array=preload("res://scripts/doudizhu/table_mind.gd").STYLES.get(identity,[])
	if not profile.is_empty(): personality=float(profile[2])
	var complexity:=clampf(log(1.0+float(decision.get("nodes",0)))/log(60.0),0.0,1.0)
	if stage!="play":
		complexity=clampf(float(decision.get("uncertainty",0.45)),0.0,1.0)
	else:
		var sizes: Array=observation.get("hand_sizes",[])
		if sizes.size()==3:
			var landlord:=int(observation.get("landlord",-1))
			var closest:=20
			for other in 3:
				if other!=seat: closest=mini(closest,int(sizes[other]))
			var own:=int(sizes[seat])
			var reason:=str(decision.get("reason_code",""))
			if reason in ["play_out","go_out","only_pass"]: complexity=0.0
			elif reason=="pass_teammate": complexity=.12
			elif reason in ["feed_partner","cover_exit"]: complexity=.58 if reason=="cover_exit" else .33
			else:
				var close_call:=0.17*float(decision.get("uncertainty",0.0))
				complexity=clampf(complexity+0.13*float(closest<=3)+0.12*float(reason=="pass_teammate")+close_call,0.0,1.0)
				if allow_long and level>=2 and own in range(3,9) and closest<=3 and complexity>=0.85:
					var roll:=rng.randf()
					if roll<0.075:
						var control_options:=0
						for move in observation.get("legal_actions",[]):
							if move.get("pattern") in ["bomb","rocket"]: control_options+=1
						if level==3 and control_options>=2 and roll<0.006: return rng.randf_range(10.0,20.0)
						if seat==landlord and control_options>0: return rng.randf_range(8.0,15.0)
						return rng.randf_range(6.0,12.0 if seat!=landlord else 10.0)
	return lerpf(limits.x,limits.y,clampf(complexity*0.72+personality+rng.randf_range(0.0,0.34),0.0,1.0))
