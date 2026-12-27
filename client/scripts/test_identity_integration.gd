extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Growth = preload("res://scripts/identity_growth.gd")

var failures := 0
var checks := 0

func expect(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func _initialize() -> void:
	var wallet := Wallet.new()
	var path := OS.get_temp_dir().path_join("jph-identity-integration-%s.json" % OS.get_process_id())
	wallet.storage_path = path
	wallet.manual_storage_path = path + ".manual"
	wallet.open_betting()
	wallet.balance = 700000
	wallet.cash_balance = 800
	wallet.diamond_balance = 25
	expect(not wallet.tier_unlocked(1), "new profile locks higher tables")
	expect(wallet.exchange_offer("cash", 1, 0) != "", "wallet blocks locked offer")
	expect(wallet.save_manual_slot(), "older manual save")
	expect(wallet.exchange_offer("cash", 0, 0) == "", "diamond-to-cash committed")
	expect(wallet.load_manual_slot() and wallet.load_state(), "manual restore runs")
	expect(wallet.cash_balance == 1600 and wallet.diamond_balance == 17, "manual restore retains both sides of conversion")
	for tier in 3:
		var rule: Dictionary = Growth.POLICY.rules[tier]
		var count := maxi(int(rule.stage_count), int(rule.count) - int(wallet.identity_profile.count))
		for i in count:
			wallet.queue_activity_settlement("blackjack", "%s-%s" % [tier, i], [], tier, 30000)
		expect(wallet.save_state(), "settlements and identity saved")
		var previous: int = wallet.balance
		expect(wallet.apply_identity().get("result") == "passed", "certification succeeds")
		expect(wallet.tier_unlocked(tier + 1) and wallet.balance == previous, "certification unlocks tier without debit")
	expect(wallet.load_state() and int(wallet.identity_profile.current) == 3, "highest identity survives loading")
	var recorded: int = wallet.identity_profile.count
	wallet.queue_activity_settlement("blackjack", "0-0", [], 0, 30000)
	expect(wallet.save_state() and wallet.identity_profile.count == recorded, "duplicate event does not increment progression")
	for i in Growth.POLICY.demote:
		wallet.queue_activity_settlement("dice", "low-%s" % i, [], 0, 100)
	expect(wallet.save_state() and wallet.identity_profile.current == 2 and wallet.identity_profile.highest == 3, "demotion retains highest identity")
	for i in Growth.POLICY.recover:
		wallet.queue_activity_settlement("slots", "recover-%s" % i, [], 2, 1000)
	expect(wallet.save_state() and wallet.apply_identity().get("result") == "passed", "recovery with retained experience")
	for rung in wallet.Growth.POLICY.grants.size() + 1:
		const Ddz = preload("res://scripts/doudizhu_config.gd")
		var base: int = Ddz.TOP_STAKES[rung]
		for i in Ddz.TOP_FUNDING_ROUNDS[rung]:
			wallet.queue_activity_settlement("doudizhu", "top-%d-%d" % [rung, i], [], 3, base * 3, base)
		expect(wallet.save_state(), "top room funding saved")
		expect(wallet.identity_profile.top_awarded == rung + 1 and wallet.cash_balance >= Ddz.top_minimum(Ddz.TOP_STAKES[rung + 1]), "crossed top room bank requirement")
	expect(wallet.load_state() and wallet.identity_profile.top_awarded == 4, "top funding receipts survive reload")
	wallet.cash_balance = 10
	wallet.storage_path = path.path_join("cannot-write")
	expect(not wallet.claim_cash_recovery().ok and wallet.cash_balance == 10 and wallet.cash_recovery_count == 0, "aid rolls back on save failure")
	wallet.storage_path = path
	expect(wallet.claim_cash_recovery().ok and wallet.cash_balance == 800, "cash aid fills the shortfall")
	expect(not wallet.claim_cash_recovery().ok, "cash aid cannot be claimed twice")
	var slots := preload("res://scripts/slots_session.gd").new()
	slots.wallet = wallet
	slots.table_tier = 0
	slots.rng.seed = 17
	var before_slots: int = wallet.identity_profile.count
	expect(slots.begin(), "real slot spin debits and saves pending result")
	var pending_balance: int = wallet.balance
	wallet.storage_path = path.path_join("cannot-write")
	slots.finish()
	expect(wallet.balance == pending_balance and not wallet.slots_pending.is_empty() and wallet.identity_profile.count == before_slots, "slot failure retains pending round without credit")
	wallet.storage_path = path
	slots.finish()
	slots.finish()
	expect(wallet.identity_profile.count == before_slots + 1 and wallet.slots_pending.is_empty(), "slot retry settles exactly once")
	slots.free()
	wallet.open_betting()
	wallet.table_tier = 0
	wallet.at_table = true
	wallet.draft = [100]
	var before_open: int = wallet.balance
	var before_npcs: Dictionary = wallet.npc_banks.duplicate()
	wallet.storage_path = path.path_join("cannot-write")
	expect(not wallet.confirm_bet() and wallet.balance == before_open and wallet.draft == [100] and wallet.npc_banks == before_npcs, "failed blackjack open retains wager draft and bankrolls")
	wallet.storage_path = path
	wallet.bet = 100
	wallet.begin_round(true)
	var hand_id: String = wallet.player.settlement_id
	expect(wallet.load_state() and wallet.phase == "dealing" and wallet.player.settlement_id == hand_id and wallet.balance == before_open - 100, "restart restores committed blackjack hand and original debit")
	# Set up a push with distinct physical cards from this saved shoe.
	for seat in [wallet.player, wallet.dealer] + wallet.npcs:
		for rank in ["10","8" if seat.id == "" else "7"]:
			var index: int = wallet.shoe.find_custom(func(c): return c.rank == rank)
			seat.cards.append(wallet.shoe.pop_at(index))
	wallet.deal_pass = 2
	wallet.phase = "acting"
	var after_open: int = wallet.balance
	wallet.storage_path = path.path_join("cannot-write")
	expect(wallet.request_double().status == "save_failed" and wallet.balance == after_open and wallet.player.stake == 100 and not wallet.player.has("double_count"), "failed blackjack double rolls back")
	wallet.storage_path = path
	for npc in wallet.npcs:
		npc.stood = true
	wallet.phase = "dealer"
	var before_blackjack: int = wallet.identity_profile.count
	wallet.settle()
	expect(wallet.pending_result.returned == 100 and wallet.identity_profile.count == before_blackjack + 1, "real blackjack push returns the wager and persists progression")
	var fallback_path := path + ".fallback"
	wallet.storage_path = fallback_path
	var backup := wallet.snapshot().duplicate(true)
	expect(Wallet.write_snapshot(fallback_path + ".bak", backup), "recovery fixture has a valid backup")
	var invalid := FileAccess.open(fallback_path, FileAccess.WRITE)
	invalid.store_string("{invalid-current")
	invalid.close()
	expect(wallet.load_state() and wallet.loaded_from_backup, "invalid current falls back to valid backup")
	var preserved := FileAccess.get_file_as_string(fallback_path + ".bak")
	expect(wallet.save_state() and wallet.load_state() and not wallet.loaded_from_backup, "recovery writes a valid primary")
	expect(FileAccess.get_file_as_string(fallback_path + ".bak") == preserved, "first recovery save preserves valid backup")
	var malformed := wallet.snapshot().duplicate(true)
	malformed.npcs[0] = "bad seat"
	expect(not wallet.restore(malformed) and wallet.pending_result.returned == 100, "malformed seat is rejected without mutating the live round")
	wallet.balance = Growth.MAX_INTEGER
	wallet.cash_balance = Growth.MAX_INTEGER - 1
	expect(wallet.save_state() and wallet.load_state() and wallet.save_state() and wallet.load_state(), "maximum wallet survives repeated disk writes")
	expect(wallet.balance == Growth.MAX_INTEGER and wallet.cash_balance == Growth.MAX_INTEGER - 1, "maximum wallet round-trips exactly")
	for filename in DirAccess.get_files_at(fallback_path.get_base_dir()):
		if filename.begins_with(fallback_path.get_file() + ".damaged-"):
			DirAccess.remove_absolute(fallback_path.get_base_dir().path_join(filename))
	for file in [path, path + ".bak", path + ".manual", fallback_path, fallback_path + ".bak"]:
		DirAccess.remove_absolute(file)
	wallet.free()
	print("IDENTITY_INTEGRATION checks=%d failures=%d isolated=true" % [checks, failures])
	quit(1 if failures else 0)
