extends SceneTree

const Dice = preload("res://scripts/dice_session.gd")
const Slots = preload("res://scripts/slots_session.gd")
const Tables = preload("res://scripts/table_tiers.gd")
const Tasks = preload("res://scripts/daily_tasks.gd")
const Offers = preload("res://scripts/shop_offers.gd")

func _initialize() -> void:
	var rows := []
	for tier in 4:
		var sums := {"small":0,"tie":0,"big":0}
		var wins := {"small":0,"tie":0,"big":0}
		var stake := int(Tables.minimum("dice",tier))
		for a in range(1,7):
			for b in range(1,7):
				for c in range(1,7):
					for d in range(1,7):
						for option in sums:
							var evaluated: Dictionary = Dice.evaluate([a,b,c,d],option,stake,tier)
							sums[option] += int(evaluated.returned)
							wins[option] += 1 if evaluated.returned > 0 else 0
		var dice := {}
		for option in sums: dice[option] = float(sums[option]) / (1296.0 * stake)
		var max_stake := int(Tables.slots_bets(tier).back())
		var weight_sum := 0
		for weight in Slots.TRIPLE_WEIGHTS: weight_sum += int(weight)
		var ordinary := float(Slots.PAIR_TICKETS) / Slots.DRAW_SCALE
		for i in Slots.MULTIPLIERS.size():
			ordinary += float(Slots.triple_tickets(tier)) / Slots.DRAW_SCALE * float(Slots.TRIPLE_WEIGHTS[i]) / weight_sum * float(Slots.evaluate([i,i,i],max_stake,tier).returned) / max_stake
		var guaranteed := 0.0
		for i in Slots.VISIT_SYMBOLS:
			guaranteed += float(Slots.evaluate([i,i,i],max_stake,tier).returned) / max_stake / float(Slots.VISIT_STEPS.back())
		for i in Slots.HIGH_STEPS.size():
			var symbol := i + 3
			guaranteed += float(Slots.evaluate([symbol,symbol,symbol],max_stake,tier).returned) / max_stake / float(Slots.HIGH_STEPS[i])
		rows.append({"tier":tier,"dice_exact_minimum_stake_rtp":dice,
			"dice_winning_cases":wins,"dice_minimum":stake,"dice_profit_percent":Tables.percent("dice",tier),
			"slots_ordinary_rtp_at_max_stake":ordinary,
			"slots_long_run_upper_bound":ordinary+guaranteed})
	var daily := {}
	var at := 1800000000.0
	for i in 4: Tasks.add_event(daily,"blackjack","audit-%d" % i,at)
	var record: Dictionary = daily[Tasks.cycle_key(at)]
	var cash := 0
	for i in Tasks.TASKS.size():
		var reward := Tasks.reward(i,false,record)
		if reward.reached: cash += int(reward.amount)
	for i in Tasks.MILESTONES.size():
		var reward := Tasks.reward(i,true,record)
		if reward.reached: cash += int(reward.amount)
	assert(cash == 130)
	var total_cash := 800 + 988
	var diamonds := 218
	while diamonds >= Offers.DIAMOND_COSTS[0]:
		var offer: Dictionary = Offers.quote("cash",0)
		diamonds -= int(offer.cost)
		total_cash += int(offer.amount)
	assert(total_cash == 23388 and diamonds == 2)
	var report := {"kind":"source_rule_audit_not_player_cohort_simulation", "tiers":rows,
		"daily_tasks":Tasks.TASKS,"daily_milestones":Tasks.MILESTONES,
		"chip_offer_costs":Offers.CHIP_COSTS,"chips_per_cash":Offers.CHIPS_PER_CASH,
		"single_game_four_settlements_daily_task_cash":cash,
		"all_gift_codes_fresh_machine_cash_after_exchange":total_cash,
		"remaining_diamonds":diamonds,
		"limitations":["slots bound assumes empty initial pools, bounded wager ladder and long-run inflow; includes intentionally overcounted replacements",
			"slots bound excludes tasks and activities; not a finite-session or strategy simulation",
			"dice assumes uniform independent dice; enumerates all 1296 cases via production evaluator",
			"no production player storage accessed; code availability depends on machine receipts"]}
	print(JSON.stringify(report))
	print("IDENTITY_ECONOMY source_evaluators=true dice_cases_per_tier=1296 daily_cash=",cash)
	quit()
