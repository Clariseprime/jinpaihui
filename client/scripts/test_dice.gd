extends SceneTree

const Model = preload("res://scripts/dice_session.gd")
const Wallet = preload("res://scripts/blackjack_session.gd")

class FaultWallet:
	extends Node
	signal changed
	const Profile = preload("res://scripts/player_profile.gd")
	var persistence := true
	var balance := 12000
	var dice_state: Dictionary = {}
	var npc_banks := {"luo":30000,"shen":24000}
	var player_profile: Dictionary = Profile.fresh()
	var pending_activity_events: Array = []
	func tier_unlocked(_tier: int) -> bool: return true
	func queue_activity_settlement(_game: String, _id: String, _facts: Array, _tier: int, _wager: int) -> void: pass
	func save_state() -> bool: return false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var counts := {"small":0,"tie":0,"big":0,"leopard":0}
	for a in range(1,7):
		for b in range(1,7):
			for c in range(1,7):
				for d in range(1,7):
					var faces := [a,b,c,d]
					var expected := "leopard" if a==b and b==c and c==d else ("small" if a+b+c+d<14 else ("tie" if a+b+c+d==14 else "big"))
					counts[expected] += 1
					for choice in Model.OPTIONS:
						var out: Dictionary = Model.evaluate(faces,choice,100)
						assert(out.winning==expected)
						assert(out.returned==(800 if choice=="tie" else 200) if choice==expected else out.returned==0)
	assert(counts=={"small":572,"tie":146,"big":572,"leopard":6})
	var wallet := Wallet.new()
	wallet.persistence = false
	root.add_child(wallet)
	var game := Model.new()
	game.wallet = wallet
	root.add_child(game)
	game.select("tie")
	game.add_chip(100)
	game.pending_faces = [2,3,4,5]
	assert(game.confirm() and game.queued and wallet.balance==12000 and wallet.dice_state.is_empty())
	assert(game.npcs[0].stake==0 and game.npcs[1].stake==0)
	game.landed()
	assert(game.phase=="revealing" and wallet.balance==11900)
	assert(not game.confirm() and wallet.balance==11900)
	var pending: Dictionary = wallet.snapshot().duplicate(true)
	assert(game.settle() and wallet.balance==12700)
	assert(not game.settle() and wallet.balance==12700)
	assert(wallet.player_profile.games.dice.count==1 and wallet.player_profile.games.dice.wins==1)
	assert(wallet.player_profile.games.dice.sevens==1 and wallet.Profile.metric(wallet.player_profile, "feat.club_dice_6") == 1)
	var recovered := Wallet.new()
	recovered.persistence = false
	root.add_child(recovered)
	assert(recovered.restore(pending))
	var recovering := Model.new()
	recovering.wallet = recovered
	root.add_child(recovering)
	assert(recovered.balance==12700 and recovering.phase=="result")
	assert(not recovering.settle() and recovered.player_profile.games.dice.count==1)
	var bad: Dictionary = pending.duplicate(true)
	bad.dice_state.faces = [0,2,3,4]
	assert(not recovered.restore(bad))
	assert(game.new_round())
	game.select("small")
	game.add_chip(100)
	game.pending_faces = [3,3,3,3]
	game.landed()
	assert(game.confirm() and game.settle() and wallet.balance==12600)
	assert(wallet.player_profile.games.dice.losses==1)
	var fault := FaultWallet.new()
	root.add_child(fault)
	var failing := Model.new()
	failing.wallet = fault
	root.add_child(failing)
	failing.select("big")
	failing.add_chip(500)
	failing.landed()
	var old_banks: Dictionary = fault.npc_banks.duplicate(true)
	assert(not failing.confirm() and fault.balance==12000 and fault.npc_banks==old_banks and fault.dice_state.is_empty())
	fault.persistence = false
	failing.pending_faces = [6,5,5,4]
	assert(failing.confirm())
	fault.persistence = true
	var committed_banks: Dictionary = fault.npc_banks.duplicate(true)
	assert(not failing.settle() and fault.balance==11500 and fault.dice_state.status=="pending")
	assert(fault.npc_banks==committed_banks and fault.player_profile.games.dice.count==0)
	fault.persistence = false
	assert(failing.settle() and fault.balance==12500 and fault.player_profile.games.dice.count==1)
	print("DICE_LOGIC PASS all1296=true counts=",counts," early_no_debit=true debit_once=true payout_once=true resume_once=true invalid_save_rejected=true write_failure_rollback=true leopard=true profile=true")
	quit()
