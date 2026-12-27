extends SceneTree
const Cards=preload("res://scripts/doudizhu/cards.gd")
# Frozen pre-change metric for comparable histograms.
func _hand_quality(cards: Array) -> int:
	var counts := {}
	for card in cards:
		var rank := Cards.rank_of(int(card))
		if rank < 0:
			continue
		counts[rank] = int(counts.get(rank, 0)) + 1
	var score := 0
	score += int(counts.get(17, 0)) * 14
	score += int(counts.get(16, 0)) * 10
	score += int(counts.get(15, 0)) * 6
	score += int(counts.get(14, 0)) * 3
	score += int(counts.get(13, 0)) * 2
	score += int(counts.get(12, 0)) * 1
	for rank in counts.keys():
		var count := int(counts[rank])
		if count >= 4:
			score += 26
		elif count == 3:
			score += 7
		elif count == 2:
			score += 3
	var longest_run := 0
	var run := 0
	for rank in range(3, 15):
		if int(counts.get(rank, 0)) >= 1:
			run += 1
			if run > longest_run:
				longest_run = run
		else:
			run = 0
	if longest_run >= 5:
		score += (longest_run - 4) * 4
	for rank in range(3, 15):
		if int(counts.get(rank, 0)) == 1:
			score -= 1
	return score
const Game = preload("res://scripts/doudizhu/session.gd")

func check_rounds() -> void:
	for k in 32:
		var game := Game.new()
		var config := {"round_id":"fair-%s"%k, "seed":"9421", "base_stake":25,
			"ruleset_id":"classic_call_rob_v1", "difficulty":"顶富", "joker_magnet":k%2==1}
		assert(game.create(config).ok)
		for attempt in 2:
			var snap: Dictionary = game.export_snapshot().snapshot
			var policy: Dictionary = snap.deal_policy
			assert(policy.scoring_basis==Game.RANDOM_DEAL_POLICY and policy.candidate_count==1)
			assert(policy.chosen_index==0 and not policy.has("scores"))
			if config.joker_magnet:
				assert(snap.hands[0].has(52) and snap.hands[0].has(53))
			var resumed := Game.new()
			assert(resumed.restore(JSON.parse_string(JSON.stringify(snap))).ok)
			assert(resumed.export_snapshot().snapshot.hands==snap.hands)
			var invalid := snap.duplicate(true)
			invalid.deal_policy.chosen_index=(policy.chosen_index+1)%14
			assert(not Game.new().restore(invalid).ok)
			if attempt==0:
				for tier in Game.DIFFICULTY_CANDIDATES:
					var plain := Game.new()
					config.difficulty=tier
					assert(plain.create(config).ok)
					var other: Dictionary = plain.export_snapshot().snapshot
					assert(other.hands==snap.hands and other.bottom==snap.bottom)
					assert(other.rng_shuffle_state==snap.rng_shuffle_state)
			if attempt==1: break
			for i in 4:
				var view := game.observe(-1)
				var command := {"type":"bid" if i<3 else "redeal", "score":0, "seat":view.current_seat,
					"expected_revision":view.revision, "command_id":"bid-%s"%i}
				assert(game.dispatch(command).ok and resumed.dispatch(command).ok)
			assert(game.export_snapshot().snapshot.hands==resumed.export_snapshot().snapshot.hands)
	print("PASS all tiers identical, magnet, restore, redeal, invalid selection")

func _initialize() -> void:
	check_rounds()
	var args := OS.get_cmdline_user_args()
	if args.size()>1:
		var previous: Array = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		assert(previous.size()==64)
		var legacy := {}
		for data in previous:
			var old := Game.new()
			var restored := old.restore(data)
			assert(restored.ok,str(restored))
			# JSON numbers are floats. Compare each physical ID after integer restoration.
			var saved: Dictionary = old.export_snapshot().snapshot
			for seat in 3:
				assert(saved.hands[seat]==data.hands[seat].map(func(id): return int(id)))
			assert(saved.bottom==data.bottom.map(func(id): return int(id)))
			legacy[data.deal_policy.scoring_basis]=true
		assert(legacy.has(Game.FIRST_DEAL_POLICY) and legacy.has("all_seats_structure_v2"))
		print("PASS legacy snapshots ",previous.size())
	var trials := 100000 if args.is_empty() else int(args[0])
	var game := Game.new()
	for tier in Game.DIFFICULTY_CANDIDATES:
		var rng := RandomNumberGenerator.new()
		rng.seed=20261213
		var rockets := [0,0,0]
		var bombs := [0,0,0,0,0]
		var power := [0,0,0,0,0]
		var extreme := 0
		var together := 0
		var singles := 0
		var triples := 0
		var unfiltered := 0
		for k in trials:
			# Pair each sample with the same starting shuffle across builds and tiers.
			rng.seed = 20261213+k
			var deal := game._deal_with_policy(rng,tier)
			unfiltered += int(deal.policy.scoring_basis == Game.RANDOM_DEAL_POLICY)
			var mask := 0
			var total := 0
			var peak := 0
			for seat in 3:
				var hand: Array = deal.hands[seat]
				assert(hand.size()==17)
				for count in Cards.deck_summary(hand).counts:
					singles += int(count==1)
					triples += int(count==3)
				var rocket := hand.has(52) and hand.has(53)
				rockets[seat]+=int(rocket)
				var n := 0
				var run := 0
				var last := -1
				for id in hand:
					mask |= 1 << int(id)
					var rank := int(id)>>2
					run = run+1 if last==rank else 1
					last=rank
					n+=int(run==4)
				total+=n
				together+=int(rocket and n>0)
				var strength := _hand_quality(hand)
				peak=maxi(peak,strength)
				power[clampi(strength/20,0,4)]+=1
			assert(deal.bottom.size()==3)
			for id in deal.bottom: mask |= 1<<int(id)
			assert(mask==(1<<54)-1)
			bombs[mini(total,4)]+=1
			extreme+=int(peak>=80)
		print("DEAL ",tier," n=",trials," rockets=",rockets," bombs=",bombs," power=",power," extreme=",extreme," together=",together," singles=",singles," triples=",triples," unfiltered=",unfiltered)
	quit()
