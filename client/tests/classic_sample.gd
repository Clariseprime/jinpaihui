extends SceneTree
const Game = preload("res://scripts/doudizhu/session.gd")
const Cut = preload("res://scripts/doudizhu/cut.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0]
	var trials := int(args[1])
	var sample := FileAccess.open(path+".bin",FileAccess.WRITE)
	assert(sample!=null)
	var snapshots := []
	for k in trials:
		var game := Game.new()
		var tier: String = Game.DIFFICULTY_CANDIDATES.keys()[k%4]
		var created := game.create({"round_id":"audit-%d"%k,"seed":str(20261213+k),"base_stake":25,"difficulty":tier,"ruleset_id":Cut.IDS[0]})
		assert(created.ok)
		var data: Dictionary = game.export_snapshot().snapshot
		var pack := PackedByteArray()
		for hand in data.hands:
			assert(hand.size()==17)
			pack.append_array(PackedByteArray(hand))
		pack.append_array(PackedByteArray(data.bottom))
		assert(pack.size()==54)
		sample.store_buffer(pack)
		if k<64: snapshots.append(data)
	sample.close()
	var out := FileAccess.open(path+".json",FileAccess.WRITE)
	out.store_string(JSON.stringify(snapshots))
	out.close()
	print("SAMPLE PASS deals=",trials)
	quit()
