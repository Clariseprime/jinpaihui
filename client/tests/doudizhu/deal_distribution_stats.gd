extends SceneTree

const Session = preload("res://scripts/doudizhu/session.gd")
const Cards = preload("res://scripts/doudizhu/cards.gd")
const SAMPLE_COUNT := 100000

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for tier in ["新手", "中级", "老手", "顶富"]:
		var quality_sum := [0, 0, 0]
		var rocket_hands := [0, 0, 0]
		var bomb_hands := [0, 0, 0]
		var bomb_total := 0
		var npc_advantage_sum := 0
		var high_hand_count := [0, 0, 0]
		var first_player_fingerprint := ""
		for index in SAMPLE_COUNT:
			var game = Session.new()
			var created: Dictionary = game.create({
				"round_id": "deal-baseline-%06d" % index,
				"ruleset_id": "classic_call_rob_v1",
				"seed": str(7000000 + index),
				"starting_bidder": 0,
				"base_stake": 100,
				"multiplier_cap": 16,
				"difficulty": tier,
			})
			if not created.ok:
				push_error("baseline create failed: %s" % str(created))
				quit(2)
				return
			var snapshot: Dictionary = game.export_snapshot().snapshot
			var hands: Array = snapshot.hands
			var npc_quality := 0
			for seat in 3:
				var hand: Array = hands[seat]
				var q := game._hand_quality(hand)
				quality_sum[seat] += q
				if q >= 55: high_hand_count[seat] += 1
				var counts := {}
				for card in hand:
					var rank := Cards.rank_of(int(card))
					counts[rank] = int(counts.get(rank, 0)) + 1
				if int(counts.get(16, 0)) > 0 and int(counts.get(17, 0)) > 0:
					rocket_hands[seat] += 1
				var bombs := 0
				for rank in range(3, 16):
					if int(counts.get(rank, 0)) == 4: bombs += 1
				bomb_hands[seat] += int(bombs > 0)
				bomb_total += bombs
				if seat > 0: npc_quality += q
			npc_advantage_sum += float(npc_quality) / 2.0 - float(game._hand_quality(hands[0]))
			if index == 0:
				first_player_fingerprint = JSON.stringify(hands)
			game = null
		print("DEAL_BASELINE tier=%s n=%d mean_quality=%.4f,%.4f,%.4f rocket_rate=%.5f,%.5f,%.5f bomb_hand_rate=%.5f,%.5f,%.5f bombs_per_deal=%.5f npc_mean_minus_player=%.4f high_quality_rate(q>=55)=%.5f,%.5f,%.5f first_deal=%s" % [
			tier, SAMPLE_COUNT,
			float(quality_sum[0]) / SAMPLE_COUNT, float(quality_sum[1]) / SAMPLE_COUNT, float(quality_sum[2]) / SAMPLE_COUNT,
			float(rocket_hands[0]) / SAMPLE_COUNT, float(rocket_hands[1]) / SAMPLE_COUNT, float(rocket_hands[2]) / SAMPLE_COUNT,
			float(bomb_hands[0]) / SAMPLE_COUNT, float(bomb_hands[1]) / SAMPLE_COUNT, float(bomb_hands[2]) / SAMPLE_COUNT,
			float(bomb_total) / SAMPLE_COUNT, float(npc_advantage_sum) / SAMPLE_COUNT,
			float(high_hand_count[0]) / SAMPLE_COUNT, float(high_hand_count[1]) / SAMPLE_COUNT, float(high_hand_count[2]) / SAMPLE_COUNT,
			first_player_fingerprint.sha256_text().substr(0, 12),
		])
	quit(0)
