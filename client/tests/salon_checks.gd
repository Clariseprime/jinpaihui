extends SceneTree
const Wallet=preload("res://scripts/blackjack_session.gd")
const Commerce=preload("res://scripts/account_commerce.gd")
const Items=preload("res://scripts/shop_items.gd")

class FailWallet extends Wallet:
	func save_state() -> bool: return false

func _initialize() -> void:
	var w := Wallet.new()
	w.storage_path=OS.get_temp_dir().path_join("salon-%s-%s.json"%[OS.get_process_id(),Time.get_ticks_usec()])
	w.manual_storage_path=w.storage_path+".manual"
	w.persistence=true
	w.open_betting()
	w.cash_balance=647
	assert(Commerce.apply_salon(w,"felt",1,true)!="")
	assert(Commerce.apply_salon(w,"felt",1,false)!="")
	assert(Commerce.apply_salon(w,"other",1,true)!="")
	assert(Commerce.apply_salon(w,"felt",4,true)!="")
	assert(w.cash_balance==647)
	w.cash_balance=6000
	w.shop_inventory.magnets[0]=4
	var legacy:=w.snapshot()
	legacy.shop_inventory.erase("felt")
	legacy.shop_inventory.erase("vista")
	assert(w.restore(legacy))
	for kind in ["felt","vista"]:
		assert(w.shop_inventory[kind].owned==[0])
		for id in [1,2,3]:
			assert(Commerce.apply_salon(w,kind,id,true)=="")
			assert(Commerce.apply_salon(w,kind,id,true)!="")
			assert(w.shop_inventory[kind].equipped==id)
		assert(Commerce.apply_salon(w,kind,0,false)=="")
	assert(Commerce.apply_salon(w,"felt",2,false)=="")
	assert(Commerce.apply_salon(w,"vista",3,false)=="")
	var loaded := Wallet.new()
	loaded.storage_path=w.storage_path
	loaded.manual_storage_path=w.manual_storage_path
	assert(loaded.load_state())
	assert(loaded.shop_inventory==w.shop_inventory and loaded.shop_inventory.magnets[0]==4)
	assert(loaded.cash_balance==6000-6*648)
	var failed:=FailWallet.new()
	failed.persistence=true
	failed.cash_balance=1000
	assert(Commerce.apply_salon(failed,"felt",1,true)!="")
	assert(failed.cash_balance==1000 and failed.shop_inventory.felt.owned==[0])
	failed.shop_inventory=loaded.shop_inventory.duplicate(true)
	assert(Commerce.apply_salon(failed,"vista",0,false)!="")
	assert(failed.shop_inventory.vista.equipped==3)
	assert(Items.read_inventory({"felt":{"owned":[null,"bad",4,2,2],"equipped":3}}).felt=={"owned":[0,2],"equipped":0})
	for obj in [w,loaded,failed]: obj.free()
	print("SALON SAVE PASS legacy, six purchases, duplicate, insufficient cash, restore, equip, write failure rollback")
	quit()
