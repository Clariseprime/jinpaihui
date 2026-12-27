extends RefCounted

const Roster = preload("res://scripts/doudizhu_npcs.gd")

static func sprite(sheet: int, slot: int) -> AtlasTexture:
	var tex := AtlasTexture.new()
	tex.atlas=load("res://assets/doudizhu/persona_%d.png"%sheet)
	var columns := 4 if sheet in [0,2] else 3
	var w := tex.atlas.get_width()/float(columns)
	var edges:Array={
		0:[0,536,1080,1636,2172],2:[0,468,1093,1616,2172],
		3:[0,703,1454,2172],4:[0,689,1434,2172]
	}.get(sheet,[])
	var left:=roundi(slot*w) if edges.is_empty() else int(edges[slot])
	var right:=roundi((slot+1)*w) if edges.is_empty() else int(edges[slot+1])
	tex.region=Rect2(left,0,right-left,tex.atlas.get_height())
	tex.set_meta("persona",[0,4,7,11,14,17][sheet]+slot)
	tex.filter_clip=true
	return tex

static func near_rect(id: int) -> Rect2:
	return Rect2(0,586,266,359) if id<4 else Rect2(-13,653,292,292)

static func player(id: int) -> AtlasTexture:
	return sprite(0,id) if id<4 else sprite(1,id-4)

static func opponent(id: int) -> AtlasTexture:
	var index := maxi(0,Roster.IDS.find(id))
	if index<4: return sprite(2,index)
	return sprite(3+floori((index-4)/3.0),(index-4)%3)
