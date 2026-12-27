extends SceneTree

const Session = preload("res://scripts/doudizhu/session.gd")
const AI = preload("res://scripts/doudizhu/ai.gd")
const Auction = preload("res://scripts/doudizhu_auction.gd")
const SAMPLE_COUNT := 10000
const TIERS := ["新手", "中级", "老手", "顶富"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var ai_hash := FileAccess.get_file_as_string("res://scripts/doudizhu/ai.gd").sha256_text().substr(0, 12)
	var sample_count := SAMPLE_COUNT
	for argument in OS.get_cmdline_user_args():
		if str(argument).begins_with("--games="):
			sample_count = maxi(1, int(str(argument).trim_prefix("--games=")))
	for tier in TIERS:
		var agents: Array=[AI.new(), AI.new(), AI.new()]
		var wins := 0
		var landlord_games := 0
		var landlord_wins := 0
		var farmer_games := 0
		var farmer_wins := 0
		var illegal := 0
		var unfinished := 0
		var total_plays := 0
		var total_actions := 0
		for index in sample_count:
			# Every target seat is crossed with every starting bidder; no tier gets the first-bid seat systematically.
			var target_seat := int(index / 3) % 3
			var round_id := "tier-compare-%06d" % index
			var session = Session.new()
			var created: Dictionary = session.create({
				"round_id": round_id,
				"ruleset_id": "classic_call_rob_v1",
				"seed": str(9000000 + index),
				"starting_bidder": index % 3,
				"base_stake": 100,
				"multiplier_cap": 16,
				"difficulty": "新手",
			})
			if not created.ok:
				push_error("AI comparison create failed at %d: %s" % [index, str(created)])
				quit(2)
				return
			var auction: Dictionary=Auction.fresh(index % 3)
			var done := false
			var steps := 0
			while not done and steps < 200:
				steps += 1
				var public: Dictionary = session.observe(0)
				var phase := str(public.get("phase", ""))
				if phase == "finished":
					done = true
					break
				if phase == "redeal_pending":
					var redealt: Dictionary=session.dispatch({
						"command_id": "%s-redeal-%d" % [round_id, steps],
						"expected_revision": int(public.get("revision", 0)),
						"seat": -1,
						"type": "redeal",
					})
					if not redealt.ok:
						illegal += 1
						break
					var snapshot: Dictionary=session.export_snapshot().snapshot
					auction=Auction.fresh(int(snapshot.starting_bidder))
					continue
				var in_auction: bool=phase=="bidding"
				var seat := Auction.current(auction) if in_auction else int(public.get("current_seat", -1))
				if seat < 0 or seat > 2:
					illegal += 1
					break
				var actor: Dictionary = session.observe(seat)
				if in_auction:
					actor.current_seat=seat
					if auction.stage=="rob": actor.bids=[1,0,0]
				var difficulty: String = str(tier) if seat == target_seat else "中级"
				var decision: Dictionary = agents[seat].choose_action(actor, {
					"difficulty": difficulty,
					"seed": "%s:%d:%d:%s" % [round_id, int(actor.get("revision", 0)), seat, difficulty],
				})
				var action: Dictionary = decision.get("action", {})
				if not bool(decision.get("ok", false)) or action.is_empty():
					illegal += 1
					break
				if in_auction:
					var next_auction: Dictionary=Auction.advance(auction,seat,int(action.get("score",0))>0)
					if next_auction.is_empty():
						illegal += 1
						break
					auction=next_auction
					total_actions += 1
					if auction.stage in ["done", "redeal"]:
						for bid_index in 3:
							var core_view: Dictionary=session.observe(0)
							var core_seat:=int(core_view.current_seat)
							var resolution: Dictionary=session.dispatch({
								"command_id": "%s-auction-%d-%d" % [round_id, index, bid_index],
								"expected_revision": int(core_view.revision),
								"seat": core_seat,
								"type": "bid",
								"score": 1 if auction.stage=="done" and core_seat==int(auction.leader) else 0,
							})
							if not resolution.ok:
								illegal += 1
								break
						if illegal>0: break
					continue
				var command := action.duplicate(true)
				command["command_id"] = "%s-%d" % [round_id, steps]
				command["expected_revision"] = int(actor.get("revision", 0))
				command["seat"] = seat
				var applied: Dictionary = session.dispatch(command)
				if not applied.ok:
					illegal += 1
					break
				total_actions += 1
				if action.get("type", "") == "play": total_plays += 1
			if not done:
				unfinished += 1
				continue
			var result: Dictionary = session.settlement()
			if not result.ok:
				unfinished += 1
				continue
			var outcome: Dictionary = result.settlement
			var target_is_landlord: bool = target_seat == int(outcome.landlord_seat)
			var target_won: bool = (target_is_landlord and str(outcome.winner_side) == "landlord") or (not target_is_landlord and str(outcome.winner_side) == "farmers")
			if target_is_landlord:
				landlord_games += 1
				if target_won: landlord_wins += 1
			else:
				farmer_games += 1
				if target_won: farmer_wins += 1
			if target_won: wins += 1
		print("AI_TIER_RESULT tier=%s n=%d ai_hash=%s wins=%d win_rate=%.5f landlord=%d/%d farmer=%d/%d plays_per_game=%.4f actions_per_game=%.4f illegal=%d unfinished=%d" % [
			tier, sample_count, ai_hash, wins, float(wins) / sample_count,
			landlord_wins, landlord_games, farmer_wins, farmer_games,
			float(total_plays) / sample_count, float(total_actions) / sample_count, illegal, unfinished,
		])
	quit(0)
