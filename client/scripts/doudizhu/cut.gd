extends RefCounted

const Cards = preload("res://scripts/doudizhu/cards.gd")
const IDS := ["classic_call_rob_v1", "cut_single_v1", "cut_double_v1"]
const NAMES := ["经典","不洗牌","两副牌不洗牌"]

static func collected(snapshot: Dictionary) -> Array:
	var pack := []
	for event in snapshot.get("history", []):
		pack.append_array(event.move.get("cards", []))
	for hand in snapshot.get("hands", []):
		var rest: Array = hand.duplicate()
		rest.sort_custom(func(a,b): return Cards.rank_of(a) < Cards.rank_of(b))
		pack.append_array(rest)
	return pack

static func shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	for i in range(items.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp

# First round simulates a gathered table. Keep some same-rank packets intact,
# then cut the stack. Subsequent games cut the actual played pile and discards.
static func deal(rng: RandomNumberGenerator, two: bool, previous: Array) -> Array:
	var count := 108 if two else 54
	var n := 33 if two else 17
	var stack := previous
	if stack.size()!=count or not Cards.deck_summary(stack,two).ok:
		stack = []
		var ranks := range(3,16)
		shuffle(ranks,rng)
		var packets := []
		var loose := []
		var keep := rng.randi_range(4,7) if two else rng.randi_range(2,5)
		for i in ranks.size():
			var group := []
			for copy in (2 if two else 1):
				for suit in 4: group.append(54*copy + 4*(ranks[i]-3) + suit)
			shuffle(group,rng)
			if i < keep:
				var width := rng.randi_range(4,8) if two else 4
				packets.append(group.slice(0,width))
				group = group.slice(width)
			loose.append_array(group)
		loose.append_array([52,53,106,107] if two else [52,53])
		shuffle(loose,rng)
		for i in range(0,loose.size(),3): packets.append(loose.slice(i,i+3))
		shuffle(packets,rng)
		for packet in packets: stack.append_array(packet)
	var cut := rng.randi_range(0,count-1)
	var seats := [0,1,2]
	shuffle(seats,rng)
	var deck := []
	deck.resize(count)
	# A single 17/33-card block per player eventually recreates the same hands.
	# Deal gathered piles in smaller passes, retaining order inside every packet.
	var packets: Array = [n] if previous.is_empty() else ([8,8,8,9] if two else [4,4,4,5])
	var cursor := 0
	var offset := 0
	for width in packets:
		for seat in seats:
			for j in width:
				deck[(offset+j)*3+seat] = stack[(cursor+cut)%count]
				cursor+=1
		offset+=width
	for i in range(cursor,count): deck[i] = stack[(i+cut)%count]
	return deck
