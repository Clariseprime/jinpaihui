extends SceneTree

const Session = preload("res://scripts/blackjack_session.gd")
const Model = preload("res://scripts/doudizhu_model.gd")
const Shop = preload("res://scripts/shop_screen.gd")

class TestWallet extends Session:
	func save_state() -> bool:
		return false

var failed := false

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var wallet := TestWallet.new()
	wallet.persistence = false
	root.add_child(wallet)
	wallet.cash_balance = 100000
	var shop := Shop.new()
	shop.session = wallet
	root.add_child(shop)
	shop.set_filter("items")
	check(shop.item_stage.visible and shop.item_buttons.size() == 4, "Four shop purchase buttons")
	check(shop.item_prices[0].text == "120", "Entry identity prices")
	shop.item_buttons[0].pressed.emit()
	var first := wallet.counter_expiry(0)
	check(first > int(Time.get_unix_time_from_system()) and wallet.cash_balance == 99880, "Counter purchase and debit")
	shop.item_buttons[1].pressed.emit()
	check(wallet.counter_expiry(0) - first == 3 * 86400, "Same-tier duration extends")
	wallet.identity_profile.current = 3
	shop.set_filter("items")
	check(wallet.counter_expiry(0) == 0, "Top identity cannot use a lower counter")
	check(shop.item_prices[0].text == shop.Formatter.number(24000), "Top identity pays top price")
	check(wallet.buy_shop_item(0).is_empty() and wallet.counter_expiry(0) > 0 and wallet.counter_expiry(3) > 0, "Top counter covers lower tables")
	wallet.identity_profile.current = 0
	check(wallet.buy_shop_item(-1).is_empty(), "Buy magnet")
	var saved: Dictionary = wallet.snapshot()
	check(saved.shop_inventory.magnets[0] == 1, "Inventory written to snapshot")
	var old_save := saved.duplicate(true)
	old_save.erase("shop_inventory")
	check(wallet.restore(old_save) and wallet.magnet_stock() == 0, "Legacy save starts with empty inventory")
	check(wallet.restore(saved) and wallet.magnet_stock() == 1, "Inventory restored with player data")
	wallet.identity_profile.current = 1
	shop.set_filter("items")
	check(wallet.magnet_stock() == 0, "Other identity cannot access entry magnets")
	check(shop.item_prices[3].text == shop.Formatter.number(9600), "Magnet price increases by identity")
	check(wallet.buy_shop_item(-1).is_empty() and wallet.magnet_stock() == 1, "Second identity owns separate magnet")
	wallet.identity_profile.current = 0
	var legacy := saved.duplicate(true)
	legacy.shop_inventory.magnets = 3
	check(wallet.Items.read_inventory(legacy.shop_inventory).magnets == [3, 0, 0, 0], "Legacy magnet inventory maps to entry tier")
	var funded := wallet.cash_balance
	wallet.cash_balance = 0
	check(not wallet.buy_shop_item(-1).is_empty() and wallet.magnet_stock() == 1, "Insufficient cash leaves inventory unchanged")
	wallet.cash_balance = funded
	var model := Model.new()
	model.wallet = wallet
	root.add_child(model)
	wallet.persistence = true
	check(not model.start_round("11001", true) and wallet.magnet_stock() == 1 and wallet.doudizhu_state.is_empty(), "Failed round rolls back magnet")
	var cash := wallet.cash_balance
	check(not wallet.buy_shop_item(-1).is_empty() and wallet.magnet_stock() == 1 and wallet.cash_balance == cash, "Failed purchase rolls back cash and inventory")
	wallet.persistence = false
	check(model.start_round("11002", true), "Successful magnet round")
	check(wallet.magnet_stock() == 0 and wallet.shop_inventory.magnets[1] == 1, "Only current identity magnet consumed")
	if wallet.doudizhu_state.is_empty():
		quit(1)
		return
	var snap: Dictionary = wallet.doudizhu_state.snapshot
	check(snap.hands[0].has(52) and snap.hands[0].has(53) and snap.hands[0].size() == 17, "Both jokers in the initial player hand")
	var restored := Model.Logic.new()
	check(restored.restore(snap).ok, "Magnet round snapshot restores")
	var command := {}
	for i in 3:
		snap = restored.export_snapshot().snapshot
		command = {"type": "bid", "score": 0, "seat": snap.current_seat, "command_id": "pass-%d" % i, "expected_revision": snap.revision}
		check(restored.dispatch(command).ok, "Pass in auction")
	snap = restored.export_snapshot().snapshot
	command = {"type": "redeal", "seat": -1, "command_id": "redeal", "expected_revision": snap.revision}
	check(restored.dispatch(command).ok, "Redeal")
	snap = restored.export_snapshot().snapshot
	check(snap.hands[0].has(52) and snap.hands[0].has(53), "Redeal keeps both jokers")
	print("SHOP ITEMS ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
