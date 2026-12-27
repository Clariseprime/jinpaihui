extends RefCounted

const ROOT := "res://assets/audio/doudizhu/user_pack/"
const COMMAND_ROOT := "res://assets/audio/doudizhu/user_commands/"
const COMMAND_FILES := {
	"call":"01_叫地主", "no_bid":"02_不叫", "rob":"03_抢地主", "rob_max":"04_我抢",
	# No dedicated "不抢" recording is present; reuse the supplied auction refusal clip.
	"no_rob":"02_不叫", "no_double":"05_不加倍", "decline":"06_不要"
}
const PASS_FILES := ["06_不要", "08_过", "09_要不起"]
const PATTERN_FILES := {
	"triple_single":"04_三带一", "triple_pair":"05_三带对",
	"straight":"06_顺子", "pair_chain":"07_连对",
	"triple_chain":"08_飞机", "airplane_single":"08_飞机", "airplane_pair":"08_飞机",
	"four_two_single":"11_四带二", "four_two_pair":"12_四带两对",
	"bomb":"13_炸弹", "rocket":"14_王炸"
}

static func path_for(move: Dictionary, voice: String) -> String:
	if move.get("type","")!="play" or voice not in ["男声","女声"]: return ""
	var pattern: String=move.get("pattern","")
	var rank: int=int(move.get("main_rank",0))
	var token: String={11:"J",12:"Q",13:"K",14:"A",15:"2",16:"小王",17:"大王"}.get(rank,str(rank))
	var file := ""
	match pattern:
		"single":
			if rank in range(3,18): file="01_单张/单张_"+token
		"pair":
			if rank in range(3,16): file="02_对子/对子_对"+token
		"triple":
			if rank in range(3,16): file="03_三张/三张_三个"+token
		_: file=PATTERN_FILES.get(pattern,"")
	return ROOT+voice+"/"+file+".mp3" if not file.is_empty() else ""

static func command_path(command: String, voice: String) -> String:
	if voice not in ["男声","女声"] or not COMMAND_FILES.has(command): return ""
	return COMMAND_ROOT+voice+"/"+COMMAND_FILES[command]+".mp3"

static func pass_path(voice: String) -> String:
	if voice not in ["男声","女声"]: return ""
	return COMMAND_ROOT+voice+"/"+PASS_FILES.pick_random()+".mp3"
