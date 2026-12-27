extends SceneTree

const Wallet = preload("res://scripts/blackjack_session.gd")
const Model = preload("res://scripts/doudizhu_model.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for mode in [1,2]:
		var w := Wallet.new()
		w.persistence=false
		w.cash_balance=50000
		root.add_child(w)
		var m := Model.new()
		m.wallet=w
		root.add_child(m)
		assert(m.configure_difficulty("新手","中级",mode))
		for game in 3:
			assert(m.start_round(str(1520+game)))
			for step in 300:
				while m.busy: await process_frame
				if m.can_leave(): break
				if step==6:
					m.free()
					m=Model.new()
					m.wallet=w
					root.add_child(m)
					while m.busy: await process_frame
					assert(m.mode==mode)
				if m.in_doubling():
					assert(m.choose_double(1,m.doubling_seat()))
				elif m.view.phase=="redeal_pending":
					assert(m.submit({"type":"redeal"}))
				else:
					assert(m.submit(m.suggested),str([m.view.phase,m.suggested]))
			assert(m.can_leave() and Model.valid_state(w.doudizhu_state))
			var cash := w.cash_balance
			assert(m.settle() and cash==w.cash_balance)
			var info: Dictionary = w.doudizhu_state.snapshot
			print("HOST CUT PASS mode=",mode," round=",game," bombs=",info.bomb_count," rocket=",info.rocket_count," multiplier=",m.effective_multiplier())
		m.free()
		w.free()
	quit()
