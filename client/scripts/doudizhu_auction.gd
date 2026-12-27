extends RefCounted

const CURRENT_FLOW := "call_then_eligible_robs_v3"
const PREVIOUS_FLOW := "call_then_two_robs_v2"

# Seats that declined to call cannot re-enter the auction.
static func fresh(start: int) -> Dictionary:
	return {"flow":CURRENT_FLOW,"start":start,"stage":"call","queue":[start,(start+2)%3,(start+1)%3],"caller":-1,"leader":-1,"returned":false,"rob_count":0,"choices":[]}

# Saves created before CURRENT_FLOW keep their original replay rules.
static func _legacy_fresh(start: int) -> Dictionary:
	return {"start":start,"stage":"call","queue":[start,(start+2)%3,(start+1)%3],"caller":-1,"leader":-1,"returned":false,"rob_count":0,"choices":[]}

static func current(value: Dictionary) -> int:
	return int(value.queue[0]) if not value.queue.is_empty() else -1

static func actions(value: Dictionary) -> Array:
	if value.stage not in ["call","rob"]: return []
	var kind: String="call_landlord" if value.stage=="call" else "rob_landlord"
	return [{"type":kind,"take":false},{"type":kind,"take":true}]

static func advance(value: Dictionary, seat: int, take: bool) -> Dictionary:
	if value.stage not in ["call","rob"] or seat!=current(value): return {}
	var next: Dictionary=value.duplicate(true)
	var flow: String=next.get("flow","")
	next.choices.append({"seat":seat,"take":take})
	next.queue.pop_front()
	if next.stage=="call":
		if take:
			next.caller=seat
			next.leader=seat
			if flow==PREVIOUS_FLOW:
				next.queue=[(seat+2)%3,(seat+1)%3]
			next.stage="rob" if not next.queue.is_empty() else "done"
		elif next.queue.is_empty(): next.stage="redeal"
	else:
		if take:
			next.leader=seat
			next.rob_count+=1
		if next.queue.is_empty():
			if next.leader!=next.caller and not next.returned:
				next.returned=true
				next.queue=[next.caller]
			else: next.stage="done"
	return next

static func valid(value: Variant, start: int, phase: String, landlord: int) -> bool:
	if not value is Dictionary or not value.get("choices") is Array: return false
	var flow: String=value.get("flow","")
	if value.has("flow") and flow not in [CURRENT_FLOW,PREVIOUS_FLOW]: return false
	if value.choices.size()>(6 if flow==PREVIOUS_FLOW else 4): return false
	var replay:=fresh(start) if flow==CURRENT_FLOW else _legacy_fresh(start)
	if flow==PREVIOUS_FLOW: replay["flow"]=PREVIOUS_FLOW
	for choice in value.choices:
		if not choice is Dictionary or not choice.has_all(["seat","take"]): return false
		if not (choice.seat is int or choice.seat is float) or float(choice.seat)!=float(int(choice.seat)) or not choice.take is bool: return false
		replay=advance(replay,int(choice.seat),choice.take)
		if replay.is_empty(): return false
	if JSON.parse_string(JSON.stringify(replay))!=JSON.parse_string(JSON.stringify(value)): return false
	if phase=="bidding": return replay.stage in ["call","rob"]
	if phase=="redeal_pending": return replay.stage=="redeal"
	return phase in ["playing","finished"] and replay.stage=="done" and replay.leader==landlord
