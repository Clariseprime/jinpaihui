extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const HANDS := 12000

func _initialize() -> void:
	for tier in 4:
		for strategy in ["稳健", "条件加倍", "激进双加倍"]:
			simulate(tier, strategy)
	quit()

func simulate(tier: int, strategy: String) -> void:
	var game := Wallet.new()
	game.persistence = false
	game.rng.seed = 20261125 + tier * 100
	game.npc_bet_rng.seed = 20261126 + tier * 100
	game.table_tier = tier
	game.at_table = true
	var opening := Wallet.Tables.minimum("blackjack", tier)
	var wagered := 0
	var returned := 0
	var npc_wagered := 0
	var pushes := 0
	var doubles := 0
	var net_square := 0.0
	for hand in HANDS:
		# Fixed bankroll isolates rule RTP from bankruptcy and keeps both NPCs seated.
		game.balance = 10000000
		game.seat_ledger.clear()
		for id in Wallet.NPC_IDS:
			game.npc_banks[id] = 1000000
		game.open_betting()
		game.bet = opening
		game.begin_round(true)
		while game.phase == "dealing":
			game.deal_step()
		while game.phase == "acting":
			var points: int = Wallet.total(game.player.cards).points
			var dealer_rank: String = game.dealer.cards[Wallet.public_card_index(game.dealer.cards)].rank
			var dealer_weak := dealer_rank in ["2","3","4","5","6"]
			if strategy == "激进双加倍" and (points in [10,11,19,20] or (dealer_weak and points >= 13)):
				for level in 2:
					if game.can_double(level == 1):
						game.request_double(level == 1)
						doubles += 1
			elif strategy == "条件加倍" and (points == 11 or (dealer_weak and points in [10,19,20])) and game.can_double():
				game.request_double()
				doubles += 1
			if points < (13 if dealer_weak else 17):
				game.hit()
			else:
				game.stand()
		while game.phase == "npc-acting":
			game.npc_step()
		while game.phase == "dealer":
			game.dealer_step()
		var stake: int = game.pending_result.stake
		var gross: int = game.pending_result.returned
		wagered += stake
		returned += gross
		net_square += pow(float(gross - stake), 2)
		pushes += int(game.pending_result.result == "和")
		for npc in game.npcs:
			npc_wagered += int(npc.stake)
	var net := float(returned - wagered)
	var variance := maxf(0.0, net_square / HANDS - pow(net / HANDS, 2))
	var interval := 1.96 * sqrt(variance * HANDS) * 100.0 / wagered
	print("BJ tier=%d strategy=%s hands=%d rtp=%.2f%% approx95=±%.2fpp npc_each_vs_open=%.2f push=%.2f%% doubles=%d" % [tier, strategy, HANDS, returned * 100.0 / wagered, interval, npc_wagered / float(HANDS * 2 * opening), pushes * 100.0 / HANDS, doubles])
	game.free()
