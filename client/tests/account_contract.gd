extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Slots = preload("res://scripts/slots_session.gd")
const Tx = preload("res://scripts/wallet_transaction.gd")
var failures := 0

class FaultWallet extends Wallet:
	var reject := true
	var nested := false
	func save_state() -> bool:
		nested = Tx.apply(self, {"cash_balance": 0})
		return not reject

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var w := Wallet.new()
	var path := OS.get_temp_dir().path_join("jph-compat-%s-%s.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	w.storage_path = path
	w.manual_storage_path = path + ".manual"
	# Unmodified 0.2.9 serializer, synthetic IDs and balances, mid-deal.
	var raw := FileAccess.get_file_as_string("res://tests/legacy_029.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(raw)
	file.close()
	check(w.load_state(), "read old save")
	check(w.balance == 12900 and w.cash_balance == 46702 and w.diamond_balance == 20, "balances")
	check(w.phase == "dealing" and w.deal_pass == 0 and w.selected_character == 0, "round and cast")
	check(w.magnet_stock() == 1 and 1 in w.owned_card_themes, "inventory")
	check(w.exchange_offer("chips", 0, 0) != "" and w.exchange_revision == 1, "stale request")
	w.deal_step()
	var shoe := w.shoe.duplicate(true)
	var cards: Array = w.player.cards.duplicate(true)
	check(w.save_state() and w.save_manual_slot(), "write after first deal")
	check(w.purchase_character(1) == "" and w.purchase_character(1) != "", "purchase once")
	check(w.cash_balance == 46202 and w.load_manual_slot(), "manual keeps current wallet")
	var reader := Wallet.new()
	reader.storage_path = path
	check(reader.load_state() and reader.cash_balance == 46202 and 1 in reader.unlocked_characters, "durable ownership")
	check(reader.shoe == shoe and reader.player.cards == cards and reader.deal_pass == 1, "card order")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("invalid")
	file.close()
	check(reader.load_state() and reader.loaded_from_backup and reader.cash_balance == 46202, "backup recovery")
	for suffix in ["", ".bak", ".manual", ".manual.bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	w.free()
	reader.free()
	var fault := FaultWallet.new()
	fault.cash_balance = 50000
	fault.open_betting()
	var before := fault.snapshot().duplicate(true)
	check(fault.buy_shop_item(-1) != "" and fault.purchase_character(0) != "", "blocked inventory")
	check(fault.buy_card_theme(1) != "" and fault.exchange_offer("chips", 0, 0) != "", "blocked exchange")
	check(before == fault.snapshot() and not fault.nested, "rollback and reentry")
	check(not Tx.apply(fault, {"balance": -1}) and not Tx.apply(fault, {"balance": Tx.LIMIT + 1}), "invalid amount")
	var slots := Slots.new()
	slots.wallet = fault
	check(not slots.begin() and before == fault.snapshot(), "spin write failure")
	fault.reject = false
	check(slots.begin(), "spin retry")
	fault.reject = true
	var pending := fault.snapshot().duplicate(true)
	slots.finish()
	check(fault.snapshot() == pending and fault.pending_activity_events.is_empty(), "payout rollback")
	fault.reject = false
	slots.finish()
	var after := fault.snapshot().duplicate(true)
	slots.finish()
	check(after == fault.snapshot() and fault.slots_pending.is_empty(), "single payout")
	slots.free()
	fault.free()
	if failures == 0:
		print("ACCOUNT CONTRACT PASS")
	quit(1 if failures else 0)
