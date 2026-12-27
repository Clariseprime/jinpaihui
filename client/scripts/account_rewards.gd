extends RefCounted

const Transaction := preload("res://scripts/wallet_transaction.gd")
const Growth := preload("res://scripts/identity_growth.gd")
const Activities = preload("res://scripts/activity_progress.gd")
const Tasks = preload("res://scripts/daily_tasks.gd")

static func activity_reward_counts(account: Node) -> Array[int]:
	var now := Time.get_unix_time_from_system()
	var cycles: Dictionary = account.activity_cycles_at(now)
	var counts: Array[int] = []
	for index in Activities.STAGES.size():
		var cycle: Dictionary = cycles.get(index, {})
		var available := 0
		if Activities.phase(cycle, now) == "active":
			var record: Dictionary = account.activity_progress.get(cycle.id, {})
			for row in Activities.STAGES[index]:
				if int(cycle.get("rewards", {}).get(row[0], 0)) > 0 and not record.get("claimed", {}).has(row[0]) and Activities.progress(index, row, record.get("counts", {})) >= int(row[3]):
					available += 1
		counts.append(available)
	return counts

static func daily_reward_count(account: Node) -> int:
	var cycle := Tasks.cycle_key(Time.get_unix_time_from_system())
	var record: Dictionary = account.activity_progress.get(cycle, {})
	var count := 0
	for milestone in [false, true]:
		for index in (Tasks.MILESTONES.size() if milestone else Tasks.TASKS.size()):
			var reward := Tasks.reward(index, milestone, record)
			if reward.reached and not record.get("claimed", {}).has(reward.id):
				count += 1
	return count

static func claim_activity_stage(account: Node, index: int, stage_index: int) -> String:
	if index < 0 or index >= Activities.STAGES.size() or stage_index < 0 or stage_index >= Activities.STAGES[index].size():
		return "奖励不存在"
	var now := Time.get_unix_time_from_system()
	var cycle: Dictionary = account.activity_cycles_at(now).get(index, {})
	if Activities.phase(cycle, now) != "active":
		return "活动当前不可领取"
	var row: Array = Activities.STAGES[index][stage_index]
	var amount: int = int(cycle.get("rewards", {}).get(row[0], 0))
	var record: Dictionary = account.activity_progress.get(cycle.id, {})
	if amount <= 0 or record.get("claimed", {}).has(row[0]) or Activities.progress(index, row, record.get("counts", {})) < row[3]:
		return "这一阶段当前不可领取"
	return _commit_rewards(account, cycle.id, [row[0]], "cash_balance" if index == 4 else "balance", amount)

static func claim_daily_task(account: Node, index: int, milestone: bool, expected_cycle: String) -> String:
	var cycle := Tasks.cycle_key(Time.get_unix_time_from_system())
	if cycle != expected_cycle:
		return "奖励已过期"
	if index < 0 or index >= (Tasks.MILESTONES.size() if milestone else Tasks.TASKS.size()):
		return "奖励不存在"
	var record: Dictionary = account.activity_progress.get(cycle, {})
	var reward := Tasks.reward(index, milestone, record)
	if not reward.reached or record.get("claimed", {}).has(reward.id):
		return "这一阶段当前不可领取"
	return _commit_rewards(account, cycle, [reward.id], "cash_balance", int(reward.amount))

static func claim_all_daily_tasks(account: Node, expected_cycle: String) -> Dictionary:
	var cycle := Tasks.cycle_key(Time.get_unix_time_from_system())
	if expected_cycle != cycle:
		return {"error":"奖励已过期"}
	var record: Dictionary = account.activity_progress.get(cycle, {})
	var ids: Array[String] = []
	var amount := 0
	for milestone in [false, true]:
		for index in (Tasks.MILESTONES.size() if milestone else Tasks.TASKS.size()):
			var reward := Tasks.reward(index, milestone, record)
			if reward.reached and not record.get("claimed", {}).has(reward.id):
				ids.append(reward.id)
				amount += int(reward.amount)
	if ids.is_empty():
		return {"error":"没有可领取的奖励"}
	var error := _commit_rewards(account, cycle, ids, "cash_balance", amount)
	return {"error":error, "count":ids.size(), "amount":amount}

static func _commit_rewards(account: Node, cycle: String, ids: Array, currency: String, amount: int) -> String:
	if not account.persistence:
		return "预览模式，未发放奖励"
	var old_balance: int = account.get(currency)
	if amount > Growth.MAX_INTEGER - old_balance:
		return "奖励超过当前余额上限"
	var updated: Dictionary = account.activity_progress.duplicate(true)
	for id in ids:
		updated[cycle].claimed[id] = true
	var changes := {"activity_progress": updated}
	changes[currency] = old_balance + amount
	if not Transaction.commit(account, changes):
		return "领取保存失败，请重试"
	account.currency_rewarded.emit("cash" if currency == "cash_balance" else "chips", amount)
	return ""
