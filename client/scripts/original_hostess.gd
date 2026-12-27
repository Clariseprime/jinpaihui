extends Node2D

const ATLAS = preload("res://assets/original_cast/hostess_atlas.png")
const KEYS := [
	[0.0, Vector4.ZERO],
	[0.55, Vector4(-5, 8, -7, 2)],
	[1.5, Vector4(21, 86, -28, -4)],
	[2.6, Vector4(23, 84, -27, -3)],
	[3.15, Vector4(25, 85, -18, 2)],
	[4.4, Vector4.ZERO],
	[5.2, Vector4.ZERO],
]

var chest: Node2D
var neck: Node2D
var shoulder: Node2D
var elbow: Node2D
var wrist: Node2D
var idle_age := 0.0
var gesture_age := -1.0

func _ready() -> void:
	layer(self, Rect2(160, 8, 640, 1524), Vector2(310, 1519), Vector2(0.235, 0.23), preload("res://assets/original_cast/hostess_trousers.png"))
	chest = joint(self, Vector2(0, -320))
	var passive := joint(chest, Vector2(66, -159))
	layer(passive, Rect2(247, 723, 160, 293), Vector2(48, 37), Vector2(0.53, 0.41))
	layer(joint(passive, Vector2(18, 76)), Rect2(693, 723, 141, 294), Vector2(47, 30), Vector2(0.49, 0.38))
	layer(joint(passive, Vector2(34, 160)), Rect2(1150, 738, 154, 272), Vector2(35, 35), Vector2(0.37, 0.33))
	neck = joint(chest, Vector2(2, -166))
	layer(neck, Rect2(166, 9, 279, 357), Vector2(152, 323), Vector2(0.49, 0.47))
	layer(chest, Rect2(643, 5, 242, 332), Vector2(119, 276), Vector2(0.78, 0.68))
	shoulder = joint(chest, Vector2(-68, -154))
	layer(shoulder, Rect2(204, 404, 163, 252), Vector2(111, 51), Vector2(0.50, 0.41))
	elbow = joint(shoulder, Vector2(-24, 73))
	layer(elbow, Rect2(681, 402, 124, 294), Vector2(68, 36), Vector2(0.49, 0.37))
	wrist = joint(elbow, Vector2(-4, 84))
	var palm := layer(wrist, Rect2(1086, 484, 300, 141), Vector2(70, 91), Vector2(0.31, 0.31))
	palm.rotation_degrees = 88

func joint(parent: Node2D, point: Vector2) -> Node2D:
	var node := Node2D.new()
	node.position = point
	parent.add_child(node)
	return node

func layer(parent: Node2D, bounds: Rect2, pivot: Vector2, ratio: Vector2, texture: Texture2D = ATLAS) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.region_rect = bounds
	sprite.centered = false
	sprite.offset = -pivot
	sprite.scale = ratio
	parent.add_child(sprite)
	return sprite

func replay() -> void:
	gesture_age = 0.0

func pose(idle_seconds: float, gesture_seconds: float) -> void:
	var gesture := Vector4.ZERO
	if gesture_seconds >= 0.0:
		for index in range(1, KEYS.size()):
			var previous: Array = KEYS[index - 1]
			var next: Array = KEYS[index]
			if gesture_seconds <= float(next[0]):
				var blend := smoothstep(0.0, 1.0, inverse_lerp(previous[0], next[0], gesture_seconds))
				var start: Vector4 = previous[1]
				gesture = start.lerp(next[1], blend)
				break
	chest.scale.y = 1.0 + 0.006 * sin(idle_seconds * 1.55)
	neck.rotation_degrees = gesture.w
	shoulder.rotation_degrees = gesture.x
	elbow.rotation_degrees = gesture.y
	wrist.rotation_degrees = gesture.z

func _process(delta: float) -> void:
	idle_age += delta
	if gesture_age >= 0.0:
		gesture_age += delta
		if gesture_age >= float(KEYS.back()[0]):
			gesture_age = -1.0
	pose(idle_age, gesture_age)
