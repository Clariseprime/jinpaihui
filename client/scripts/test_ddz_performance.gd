extends SceneTree
const Rules = preload("res://scripts/doudizhu/rules.gd")
func _initialize():
	var old = load("res://captures/ddz_before/rules.gd")
	seed(20261213)
	var times := [[], []]
	for i in 108:
		var deck := range(54)
		if i >= 8:
			deck.shuffle()
		var hand := deck.slice(0, 20 if i < 8 or i%2 else 17)
		var results := [[], []]
		for j in 2:
			var k := (j+i)%2
			var start := Time.get_ticks_usec()
			results[k] = [old, Rules][k].legal_moves(hand,{})
			if i < 8:
				times[k].append(Time.get_ticks_usec()-start)
		if results[0] != results[1] or results[0].is_empty():
			quit(1)
			return
		for target in [results[0].front(), results[0].back(), results[0].pick_random()]:
			if old.legal_moves(hand,target) != Rules.legal_moves(hand,target):
				quit(2)
				return
	for series in times:
		series.sort()
	print("equal 108 leads 324 replies us=",times)
	quit()
