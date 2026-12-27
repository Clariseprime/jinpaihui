extends Node

const Tx = preload("res://scripts/wallet_transaction.gd")

signal changed
signal feedback(message: String)

const OPTIONS := ["small", "tie", "big"]
const NAMES := {"small": "小", "tie": "和", "big": "大"}
const NPC_IDS := ["luo", "shen"]
const Tables := preload("res://scripts/table_tiers.gd")
var table_tier := -1
const GROSS := {"small": 2, "tie": 8, "big": 2}
var wallet: Node
var phase := "shaking"
var choice := ""
var draft: Array = []
var queued := false
var npcs: Array = []
var result: Dictionary = {}
var ledger: Array = []
var seat_net := 0

func clear_ledger() -> void:
	ledger.clear()
	seat_net = 0
var rng := RandomNumberGenerator.new()
var pending_faces: Array = []
var recovery_result := false

func _ready() -> void:
	rng.randomize()
	if not wallet.dice_state.is_empty():
		result = wallet.dice_state.duplicate(true)
		table_tier=int(result.get("tier",-1))
		recovery_result = result.status == "pending"
		phase = "settling" if result.status == "pending" else "result"
		if phase == "settling":
			settle()
		choice = str(result.choice)
		npcs = result.npcs.duplicate(true)
	else:
		new_round()

static func evaluate(faces: Array, option: String, stake: int, tier: int = -1) -> Dictionary:
	var total := 0
	for face in faces:
		total += int(face)
	var leopard: bool = faces.size() == 4 and faces.all(func(value): return int(value) == int(faces[0]))
	var winning := "tie" if total == 14 else ("small" if total < 14 else "big")
	var won: bool = option == winning and not leopard
	var returned: int = stake * int(GROSS.get(option, 0)) if won else 0
	returned=Tables.adjusted_return(returned,stake,Tables.percent("dice",tier))
	return {"sum": total, "leopard": leopard, "winning": "leopard" if leopard else winning, "returned": returned, "net": returned-stake, "won": won}

static func valid_state(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not value.has_all(["id", "status", "choice", "stake", "faces", "returned", "net", "npcs", "at"]):
		return false
	if value.status not in ["pending", "settled"] or value.choice not in OPTIONS or not value.id is String:
		return false
	if not value.faces is Array or value.faces.size() != 4 or not value.npcs is Array or value.npcs.size() != 2:
		return false
	for face in value.faces:
		if not number(face) or int(face) < 1 or int(face) > 6:
			return false
	var tier: Variant=value.get("tier",-1)
	if not number(tier) or int(tier) not in [-1,0,1,2,3]: return false
	if not number(value.stake) or int(value.stake) < Tables.minimum("dice",int(tier)) or int(value.stake) > Tables.maximum("dice",int(tier)):
		return false
	var expected := evaluate(value.faces, value.choice, int(value.stake),int(tier))
	if value.has("credit_limit"):
		if value.status != "settled" or not number(value.credit_limit) or value.credit_limit < 0 or value.credit_limit >= expected.returned:
			return false
		expected.returned = int(value.credit_limit)
		expected.net = int(expected.returned) - int(value.stake)
	if not number(value.returned) or not number(value.net) or value.returned != expected.returned or value.net != expected.net:
		return false
	for i in 2:
		var npc: Variant = value.npcs[i]
		if not npc is Dictionary or not npc.has_all(["id", "stake", "choice"]):
			return false
		if npc.id != NPC_IDS[i] or npc.choice not in OPTIONS or not number(npc.stake) or npc.stake < 0 or npc.stake > (1000 if int(tier)<=0 else Tables.maximum("dice",int(tier))):
			return false
	return value.at is int or value.at is float

static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == float(int(value))

func new_round() -> bool:
	if not result.is_empty() and result.get("status") == "pending":
		return false
	phase = "shaking"
	choice = ""
	draft.clear()
	queued = false
	result = {}
	pending_faces = []
	for i in 4:
		pending_faces.append(rng.randi_range(1, 6))
	npcs = [{"id": "luo", "choice": "", "stake": 0}, {"id": "shen", "choice": "", "stake": 0}]
	changed.emit()
	return true

func draft_total() -> int:
	var total := 0
	for chip in draft:
		total += int(chip)
	return total

func editable() -> bool:
	return phase in ["shaking", "betting"] and not queued

func select(option: String) -> void:
	if editable() and (option in OPTIONS or option.is_empty()):
		choice = option
		changed.emit()

func add_chip(amount: int) -> void:
	if not editable() or amount not in Tables.denominations(table_tier):
		return
	if draft_total()+amount > Tables.maximum("dice",table_tier):
		feedback.emit("已达本桌投注上限")
		return
	if draft_total()+amount > wallet.balance:
		feedback.emit("可用筹码不足")
		return
	draft.append(amount)
	changed.emit()

func can_all_in() -> bool:
	return editable() and wallet.balance >= Tables.minimum("dice", table_tier)

func all_in() -> void:
	if can_all_in():
		draft = [mini(int(wallet.balance), Tables.maximum("dice",table_tier))]
		changed.emit()

func undo() -> void:
	if editable() and not draft.is_empty():
		draft.pop_back()
		changed.emit()

func clear() -> void:
	if editable():
		draft.clear()
		changed.emit()

func npc_bet(index: int) -> void:
	if phase != "betting" or int(npcs[index].stake) > 0:
		return
	var amount: int = [100, 200, 300, 500, 1000][rng.randi_range(0, 4)]
	var bank := int(wallet.npc_banks[NPC_IDS[index]])
	amount = Tables.npc_stake(amount,bank,"dice",table_tier) if table_tier>0 else mini(amount,bank)
	npcs[index].stake = maxi(0, amount)
	npcs[index].choice = OPTIONS[1 if rng.randf() < 0.16 else (0 if rng.randf() < 0.5 else 2)]
	changed.emit()

func landed() -> void:
	if phase != "shaking":
		return
	phase = "betting"
	changed.emit()
	if queued:
		queued = false
		confirm()

func can_confirm() -> bool:
	if not wallet.tier_unlocked(table_tier):
		return false
	var stake := draft_total()
	return editable() and choice in OPTIONS and stake >= Tables.minimum("dice", table_tier) and stake <= mini(wallet.balance, Tables.maximum("dice", table_tier))

func confirm() -> bool:
	if phase not in ["shaking", "betting"] or queued:
		return false
	var stake := draft_total()
	if not can_confirm():
		feedback.emit("请先选择大、小或和，并放入足够筹码")
		return false
	if phase == "shaking":
		queued = true
		changed.emit()
		return true
	for i in 2:
		npc_bet(i)
	var calculated := evaluate(pending_faces, choice, stake,table_tier)
	var record := {"id": "%s-%s" % [Time.get_unix_time_from_system(), rng.randi()], "status": "pending", "tier":table_tier, "choice": choice, "stake": stake, "faces": pending_faces.duplicate(), "returned": calculated.returned, "net": calculated.net, "npcs": npcs.duplicate(true), "at": Time.get_unix_time_from_system()}
	var banks: Dictionary = wallet.npc_banks.duplicate()
	for npc in npcs:
		banks[npc.id] -= int(npc.stake)
	if not Tx.apply(wallet, {"balance": wallet.balance - stake, "npc_banks": banks, "dice_state": record}):
		feedback.emit("保存失败，未扣筹码，请重试")
		return false
	result = record.duplicate(true)
	phase = "revealing"
	wallet.changed.emit()
	changed.emit()
	return true

func settle() -> bool:
	if wallet.dice_state.is_empty() or wallet.dice_state.status != "pending":
		return false
	var record: Dictionary = wallet.dice_state.duplicate(true)
	var profile: Dictionary = wallet.player_profile.duplicate(true)
	var banks: Dictionary = wallet.npc_banks.duplicate(true)
	var paid := record.duplicate(true)
	var capacity := Tx.LIMIT - int(wallet.balance)
	if int(record.returned) > capacity:
		paid["credit_limit"] = capacity
		paid.returned = capacity
		paid.net = capacity - int(paid.stake)
	for npc in record.npcs:
		banks[npc.id] = mini(Tx.LIMIT, int(banks[npc.id]) + int(evaluate(record.faces, npc.choice, int(npc.stake)).returned))
	wallet.Profile.record(profile, "dice", {"stake": paid.stake, "returned": paid.returned, "result": "赢" if paid.net > 0 else ("和" if paid.net == 0 else "输"), "correct_tie": record.choice == "tie" and int(record.returned)>0, "faces": record.faces, "choice": record.choice})
	paid.status = "settled"
	var pending_count: int = wallet.pending_activity_events.size()
	var facts := ["dice:" + str(record.choice)]
	if evaluate(record.faces, record.choice, int(record.stake)).leopard:
		facts.append("leopard")
	if int(record.returned) > 0:
		facts.append("correct")
		if record.choice in ["small", "big"]: facts.append("dice_" + str(record.choice))
		if record.choice == "tie":
			facts.append("correct_tie")
	wallet.queue_activity_settlement("dice", str(record.id), facts, int(record.get("tier", -1)), int(record.stake))
	var changes := {"balance": wallet.balance + int(paid.returned), "npc_banks": banks,
		"player_profile": profile, "dice_state": paid}
	if not Tx.settle(wallet, changes, pending_count):
		phase = "settling"
		feedback.emit("结算保存失败，请点击重试结算；不会重复扣款")
		changed.emit()
		return false
	result = wallet.dice_state.duplicate(true)
	seat_net += int(result.net)
	ledger.append({"at": result.at, "stake": result.stake, "net": result.net})
	phase = "result"
	wallet.changed.emit()
	changed.emit()
	return true
