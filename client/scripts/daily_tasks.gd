extends RefCounted

const Activity = preload("res://scripts/activity_progress.gd")
const TASKS := [
	["first", "先坐一局", "完成任意 1 次玩家结算", "total", 1, 20, 20],
	["second", "再留一局", "累计完成 2 次玩家结算", "total", 2, 20, 10],
	["variety", "换桌走走", "完成 2 种玩法的玩家结算", "distinct", 2, 30, 15],
	["regular", "今晚常客", "累计完成 4 次玩家结算", "total", 4, 40, 20],
	["tour", "三桌巡场", "完成 3 种玩法的玩家结算", "distinct", 3, 50, 25]
]
const MILESTONES := [[10, 10], [20, 15], [45, 25], [65, 40], [90, 75]]

static func cycle_key(at: float) -> String:
	return "tasks:%d" % floori((at + Activity.UTC8_SECONDS) / Activity.DAY_SECONDS)

static func add_event(state: Dictionary, game: String, round_id: String, at: float) -> void:
	var cycle := cycle_key(at)
	var record: Dictionary = state.get(cycle, {"counts": {}, "seen": {}, "claimed": {}})
	var receipt := game + ":" + round_id
	if record.seen.has(receipt) or game not in Activity.GAMES:
		return
	record.seen[receipt] = true
	record.counts.total = int(record.counts.get("total", 0)) + 1
	record.counts["play:" + game] = 1
	record.counts.distinct = Activity.distinct(0, record.counts)
	state[cycle] = record

static func points(record: Dictionary) -> int:
	var total := 0
	for task in TASKS:
		if int(record.get("counts", {}).get(task[3], 0)) >= task[4]:
			total += int(task[6])
	return total

static func reward(index: int, milestone: bool, record: Dictionary) -> Dictionary:
	if milestone:
		var stage: Array = MILESTONES[index]
		return {"id": "stage:%d" % stage[0], "amount": stage[1], "reached": points(record) >= stage[0]}
	var task: Array = TASKS[index]
	return {"id": task[0], "amount": task[5], "reached": int(record.get("counts", {}).get(task[3], 0)) >= task[4]}
