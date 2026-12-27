extends "res://scripts/screen_base.gd"

signal return_requested
signal characters_requested
signal shop_requested
signal settings_requested
signal notice_requested(message: String)
const Profile = preload("res://scripts/player_profile.gd")
const Formatter = preload("res://scripts/amount_format.gd")
const CHIP_RED = preload("res://assets/chip_100.svg")
const CHIP_BLUE = preload("res://assets/chip_500.svg")
const CHIP_GOLD = preload("res://assets/chip_1000.svg")
const ChipFace = preload("res://scripts/chip_face.gd")
const HEIGHT := 24
const LAYER_STEP := 4.6
const MAX_CHIPS := 240
const CLUSTER := [Vector2(0,-52), Vector2(-72,-27), Vector2(72,-25), Vector2(-145,8), Vector2(0,22), Vector2(145,12), Vector2(-76,64), Vector2(75,69), Vector2(-149,101), Vector2(0,111), Vector2(149,104), Vector2(-218,55), Vector2(218,58), Vector2(-225,126), Vector2(225,128), Vector2(-74,146), Vector2(75,150), Vector2(0,176)]
var session: Node
var amount := 0
var chips: Array = []
var buckets: Array = []
var elapsed := 0.0
var gather_at := 0.0
var end_at := 0.0
var state := "empty"
var status: Label
var total: Label
var replay: Button
var world: Control
var hover_card: Panel
var hover_name: Label
var hover_amount: Label
var hover_note: Label
var hovered := -1
var sound_clock := 0.0
var random := RandomNumberGenerator.new()

# Visual pieces represent the complete wallet, with a bounded number of sprites.
# Denominations are randomly mixed; large balances are grouped, not truncated.
static func plan(value: int) -> Array:
	var result: Array = []
	var remaining := maxi(0, value)
	var grouping := maxi(1, int((remaining + MAX_CHIPS * 100 - 1) / (MAX_CHIPS * 100)))
	var mix := RandomNumberGenerator.new()
	mix.randomize()
	if remaining >= 5100 * grouping:
		for denomination in [1000, 1000, 1000, 500, 500, 500, 500, 100]:
			result.append(denomination * grouping)
			remaining -= denomination * grouping
	elif remaining >= 1600 * grouping:
		for denomination in [1000, 500, 100]:
			result.append(denomination * grouping)
			remaining -= denomination * grouping
	while remaining > 0:
		var ticket := mix.randf()
		var denomination := 100 if ticket < 0.94 else (500 if ticket < 0.985 else 1000)
		while denomination * grouping > remaining and denomination > 100:
			denomination = 500 if denomination == 1000 else 100
		var piece := mini(denomination * grouping, remaining)
		result.append(piece)
		remaining -= piece
	for i in range(result.size() - 1, 0, -1):
		var index := mix.randi_range(0, i)
		var previous: int = result[i]
		result[i] = result[index]
		result[index] = previous
	assert(result.size() <= MAX_CHIPS)
	return result

func _ready() -> void:
	random.randomize()
	stage = Control.new()
	stage.size = BASE
	stage.name = "ChipVaultComposition"
	add_child(stage)
	var room := TextureRect.new()
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.texture = preload("res://assets/room.png")
	room.modulate = Color(0.6, 0.6, 0.6)
	place(room, "VaultRoom", Rect2(0, 0, 1, 1))
	var table := TextureRect.new()
	table.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	table.texture = preload("res://assets/table.png")
	place(table, "EmptyVaultTable", Rect2(0, 0, 1, 1))
	world = Control.new()
	world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world.clip_contents = true
	world.position = Vector2(0, 104)
	world.size = Vector2(1672, 740)
	stage.add_child(world)
	panel(Rect2(0, 0, 1, 0.102), 0, Color(0.02, 0.04, 0.03, 0.9))
	var back := hit_area("BackFromChipVault", Rect2(0.03, 0.022, 0.14, 0.052), func(): return_requested.emit())
	button_content(back, "返回大厅", preload("res://assets/ui/home.svg"), 24, 28)
	label("我的筹码", Rect2(0.38, 0.013, 0.24, 0.058), 38)
	label("可用筹码", Rect2(0.77, 0.012, 0.18, 0.030), 17, GOLD)
	total = label("", Rect2(0.74, 0.041, 0.23, 0.043), 28)
	status = label("", Rect2(0.29, 0.17, 0.42, 0.05), 24)
	status.name = "VaultAnimationState"
	replay = hit_area("ReplayChipRain", Rect2(0.82, 0.135, 0.135, 0.05), restart)
	button_content(replay, "重新展示", preload("res://assets/ui/currency_chips_v2.png"), 20, 27, false, false)
	var navigation := preload("res://scripts/bottom_navigation.gd").new()
	stage.add_child(navigation)
	navigation.item_requested.connect(func(index: int):
		match index:
			0: return_requested.emit()
			1: characters_requested.emit()
			3: shop_requested.emit()
			2: finance_requested.emit()
	)
	build_hover()
	resized.connect(fit_safe_area)
	fit_safe_area()
	session.changed.connect(wallet_changed)
	restart()

func build_hover() -> void:
	hover_card = panel(Rect2(0, 0, 0.19, 0.127), 15, Color("112b24"))
	hover_card.name = "VaultBucketTooltip"
	hover_card.z_index = 4000
	hover_name = label("", Rect2(0.065, 0.06, 0.88, 0.25), 18, GOLD)
	hover_name.reparent(hover_card, false)
	hover_amount = label("", Rect2(0.065, 0.30, 0.88, 0.36), 27)
	hover_amount.reparent(hover_card, false)
	hover_note = label("", Rect2(0.065, 0.70, 0.88, 0.20), 14, GOLD)
	hover_note.reparent(hover_card, false)
	hover_card.hide()

func wallet_changed() -> void:
	if amount != int(session.balance): restart()

func restart() -> void:
	for child in world.get_children():
		world.remove_child(child)
		child.queue_free()
	chips.clear()
	buckets.clear()
	hovered = -1
	hover_card.hide()
	amount = int(session.balance)
	total.text = Formatter.number(amount)
	elapsed = 0.0
	sound_clock = 0.0
	gather_at = 0.0
	end_at = 0.0
	var pieces := plan(amount)
	var grouping := maxi(1, int((amount + MAX_CHIPS * 100 - 1) / (MAX_CHIPS * 100)))
	var groups := {100: [], 500: [], 1000: [], 0: []}
	for piece in pieces:
		var face := int(piece) / grouping
		groups[face if face in [100, 500, 1000] else 0].append(int(piece))
	var heights: Array[int] = []
	var grouped_pieces: Array = []
	var desired_height := maxi(10, int(ceil(pieces.size() / 14.0)))
	for face in groups:
		var values: Array = groups[face]
		if values.is_empty(): continue
		var columns := int(ceil(values.size() / float(desired_height)))
		var local_heights: Array[int] = []
		local_heights.resize(columns)
		local_heights.fill(1)
		for i in values.size() - columns:
			var index := mini(random.randi_range(0, columns - 1), random.randi_range(0, columns - 1))
			if local_heights[index] >= HEIGHT: index = local_heights.find(local_heights.min())
			local_heights[index] += 1
		heights.append_array(local_heights)
		grouped_pieces.append_array(values)
	var count := heights.size()
	assert(count <= CLUSTER.size())
	var targets: Array = []
	for column in count:
		var base: Vector2 = Vector2(836, 600) + CLUSTER[column] * 0.78 + Vector2(random.randf_range(-2, 2), random.randf_range(-2, 2))
		var hit := Control.new()
		hit.name = "VaultBucket%02d" % column
		hit.position = base - Vector2(29, 22 + (heights[column] - 1) * LAYER_STEP) - world.position
		hit.size = Vector2(58, 44 + (heights[column] - 1) * LAYER_STEP)
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		hit.hide()
		world.add_child(hit)
		hit.mouse_entered.connect(func(): hover_bucket(column))
		hit.mouse_exited.connect(func(): hovered = -1; hover_card.hide())
		buckets.append({"base": base, "amount": 0, "count": 0, "hit": hit})
		for level in heights[column]:
			targets.append({"bucket": column, "level": level})
	# Assignment is sorted by denomination; falling order remains shuffled.
	var flight_order: Array[int] = []
	for i in pieces.size(): flight_order.append(i)
	for i in range(flight_order.size()-1, 0, -1):
		var j := random.randi_range(0, i)
		var swap := flight_order[i]
		flight_order[i] = flight_order[j]
		flight_order[j] = swap
	# Let every available denomination appear in the opening wave as well.
	var first_rank := 0
	for face in [1000, 500, 100]:
		for i in grouped_pieces.size():
			if int(grouped_pieces[i]) / grouping == face:
				var other := flight_order.find(first_rank)
				var previous := flight_order[i]
				flight_order[i] = first_rank
				flight_order[other] = previous
				first_rank += 1
				break
	for i in pieces.size():
		var bucket: int = targets[i].bucket
		var level: int = targets[i].level
		var base: Vector2 = buckets[bucket].base
		buckets[bucket].amount += int(grouped_pieces[i])
		buckets[bucket].count += 1
		var anchor := Node2D.new()
		anchor.name = "VaultChip%03d" % i
		world.add_child(anchor)
		var shadow := Polygon2D.new()
		var outline := PackedVector2Array()
		for segment in 24:
			var angle := segment * TAU / 24.0
			outline.append(Vector2(cos(angle) * 31, sin(angle) * 11))
		shadow.polygon = outline
		shadow.color = Color(0, 0, 0, 0.15)
		shadow.position = Vector2(3, 7)
		anchor.add_child(shadow)
		var sprite := ChipFace.new()
		var face := int(grouped_pieces[i]) / grouping
		var art: Texture2D = CHIP_RED if face < 500 else (CHIP_BLUE if face < 1000 else CHIP_GOLD)
		sprite.configure(art, int(grouped_pieces[i]), face >= 1000)
		# SVG contains a thick edge; vertical squash puts it in the table plane.
		sprite.scale = Vector2(0.34, 0.17)
		anchor.add_child(sprite)
		var scatter := Vector2(random.randf_range(330, 1342), random.randf_range(480, 715))
		var delay := 0.55 + flight_order[i] * (1.65 / maxf(1.0, pieces.size() - 1)) + random.randf_range(0.0, 0.16)
		var duration := random.randf_range(0.78, 1.08)
		var entry := {"anchor": anchor, "sprite": sprite, "shadow": shadow, "scatter": scatter, "destination": base - Vector2(0, level * LAYER_STEP) + Vector2(random.randf_range(-1.0, 1.0), 0), "base": base, "value": int(grouped_pieces[i]), "delay": delay, "duration": duration, "level": level, "bucket": bucket, "spin": random.randf_range(-0.16, 0.16), "final_spin": random.randf_range(-0.035, 0.035), "flip_turns": random.randi_range(1, 3), "drift": random.randf_range(-110, 110), "hit_sound": false}
		chips.append(entry)
		anchor.hide()
		gather_at = maxf(gather_at, delay + duration + 0.56)
	gather_at += 0.48
	end_at = gather_at + 1.04 + maxf(0, count - 1) * 0.11 + (HEIGHT - 1) * 0.017
	if pieces.is_empty():
		set_state("zero")
		set_process(false)
	else:
		set_state("empty")
		set_process(true)

func set_state(next: String) -> void:
	state = next
	match state:
		"zero": status.text = "当前没有可用筹码"
		"empty": status.text = ""
		"rain": status.text = "筹码落桌"
		"rest": status.text = ""
		"gather": status.text = "正在整理筹码"
		"ready": status.text = "已整理完成 · 悬停筹码柱查看金额"
	replay.disabled = next not in ["ready", "zero"]

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	elapsed += delta
	sound_clock += delta
	var stage_state := "empty" if elapsed < 0.55 else ("rain" if elapsed < gather_at - 0.48 else ("rest" if elapsed < gather_at else ("gather" if elapsed < end_at else "ready")))
	if stage_state != state:
		set_state(stage_state)
		if state == "gather": Motion.sound(self, "chip_pick")
		if state == "ready": Motion.sound(self, "payout")
	for entry in chips:
		var time := elapsed - float(entry.delay)
		var anchor: Node2D = entry.anchor
		if time < 0:
			anchor.hide()
			continue
		anchor.show()
		var sprite: ChipFace = entry.sprite
		var shadow: Polygon2D = entry.shadow
		var progress := clampf(time / float(entry.duration), 0, 1)
		var bounce_time := time - float(entry.duration)
		var ground: Vector2 = entry.scatter
		var height := 900.0 * (1.0 - progress * progress)
		if bounce_time > 0:
			height = absf(sin(bounce_time * 15.0)) * 62.0 * exp(-bounce_time * 6.5) if bounce_time < 0.56 else 0.0
			ground.x += sin(minf(bounce_time, 0.56) * 2.2) * float(entry.drift) * 0.19 * minf(bounce_time / 0.56, 1.0)
		if bounce_time >= 0 and not entry.hit_sound:
			entry.hit_sound = true
			if sound_clock > 0.075:
				Motion.sound(self, "chip_place")
				sound_clock = 0.0
		var scattered := ground
		var move := elapsed - gather_at - int(entry.bucket) * 0.11 - int(entry.level) * 0.017
		var gather_progress := clampf(move / 1.04, 0, 1)
		if move >= 0:
			var ease := gather_progress * gather_progress * (3.0 - 2.0 * gather_progress)
			ground = scattered.lerp(entry.destination, ease)
			ground.y -= sin(gather_progress * PI) * 26.0
			height = 0.0
		anchor.position = ground - world.position
		anchor.z_index = int(lerpf(scattered.y, entry.base.y, gather_progress) * 3.0) + int(entry.level)
		sprite.position = Vector2(float(entry.drift) * (1.0 - progress), -height)
		sprite.rotation = lerpf(float(entry.spin), float(entry.final_spin), gather_progress) + sin(time * 8.0) * (1.0 - progress) * 0.35
		var face_angle := float(entry.flip_turns) * TAU * (1.0 - progress)
		var facing := cos(face_angle)
		sprite.scale.y = 0.17 * maxf(0.035, absf(facing)) * (1.0 if facing >= 0 else -1.0)
		sprite.set_front_visible(facing >= 0)
		shadow.scale = Vector2.ONE * clampf(1.0 - height / 1600.0, 0.4, 1.0)
		shadow.modulate.a = clampf(1.0 - height / 1100.0, 0.1, 1.0) * (1.0 - gather_progress if int(entry.level) > 0 else 1.0)
	if state == "ready":
		for bucket in buckets: bucket.hit.show()
		set_process(false)

func hover_bucket(index: int) -> void:
	if state != "ready" or index < 0 or index >= buckets.size(): return
	hovered = index
	var bucket: Dictionary = buckets[index]
	hover_card.position = Vector2(clampf(bucket.base.x - 159, 80, 1270), maxf(220, bucket.base.y - bucket.count * LAYER_STEP - 165))
	hover_name.text = "第 %02d 柱" % (index + 1)
	hover_amount.text = Formatter.number(int(bucket.amount)) + " 筹码"
	hover_note.text = "按金额分组展示" if amount > 24000 else "当前可用筹码"
	hover_card.show()
	hover_card.modulate.a = .65
	Motion.tween(hover_card,"hover_fade").tween_property(hover_card,"modulate:a",1.0,.09)

func displayed_total() -> int:
	var value := 0
	for bucket in buckets: value += int(bucket.amount)
	return value
