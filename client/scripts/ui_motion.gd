extends RefCounted

# One owner per animated property; bound tweens stop when their view is removed.
static func tween(node: Node, slot: String = "motion") -> Tween:
	if node.has_meta(slot):
		var previous: Tween = node.get_meta(slot)
		if previous != null and previous.is_valid():
			previous.kill()
	var result := node.create_tween()
	result.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	node.set_meta(slot, result)
	return result

static func enter(node: Control, delay: float = 0.0) -> void:
	node.modulate.a = 0.0
	tween(node, "entrance").tween_property(node, "modulate:a", 1.0, 0.28).set_delay(delay)

# Change only the presentation. Signals, wallet updates and gameplay timers never
# wait for these tweens. Offsets are relative to the original layout, including
# when a rapid reversal stops an earlier tween half way through.
static func arrive(node: Control, offset := Vector2(0, 9), duration := .15, opacity := .72) -> void:
	if not node.is_inside_tree(): return
	var origin: Vector2 = node.get_meta("arrival_origin", node.position)
	var running := node.has_meta("arrival_origin")
	var motion := tween(node, "arrival").set_parallel()
	if not running:
		node.set_meta("arrival_origin", origin)
		node.position = origin + offset
		node.modulate.a = opacity
	motion.tween_property(node, "position", origin, duration)
	motion.tween_property(node, "modulate:a", 1.0, duration)
	motion.finished.connect(func(): node.remove_meta("arrival_origin"))

static func open_panel(panel: Control) -> void:
	# Keep the top edge covered while the modal slides into place.
	if not panel.has_node("ArrivalEdge"):
		var edge := Control.new()
		edge.name = "ArrivalEdge"
		edge.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.add_child(edge)
		edge.anchor_right = 1.0
		edge.offset_top = -12.0
	arrive(panel, Vector2(0, 10), .18, .38)

# Only explicit cancel/close gestures use this path. Navigation, purchases and
# automatic dismissal still tear down synchronously. A closing panel keeps
# intercepting clicks until its owner receives the normal close request.
static func dismiss(panel: Control, done: Callable) -> void:
	if not panel.is_inside_tree() or panel.has_meta("leaving"): return
	panel.set_meta("leaving", true)
	var shield := Control.new()
	shield.name = "ClosingShield"
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.grow_horizontal = Control.GROW_DIRECTION_BOTH
	shield.grow_vertical = Control.GROW_DIRECTION_BOTH
	shield.offset_top = -32
	shield.focus_mode = Control.FOCUS_ALL
	shield.grab_focus()
	var origin: Vector2 = panel.get_meta("arrival_origin",panel.position)
	var motion := tween(panel, "arrival").set_parallel().set_ease(Tween.EASE_IN)
	motion.tween_property(panel, "position", origin + Vector2(0, 9), .14)
	motion.tween_property(panel, "modulate:a", 0.0, .14)
	motion.chain().tween_callback(done)

static func bind_field(field: Control) -> void:
	var highlight := func(active: bool):
		tween(field, "field_light").tween_property(field, "self_modulate", Color(1.12,1.08,1.02) if active else Color.WHITE, .10)
	field.focus_entered.connect(highlight.bind(true))
	field.focus_exited.connect(highlight.bind(false))
	field.mouse_entered.connect(highlight.bind(true))
	field.mouse_exited.connect(func(): highlight.call(field.has_focus()))

static func sound(node: Node, kind: String) -> void:
	if node.is_inside_tree():
		node.get_tree().call_group("casino_audio", "play", kind)

# Keep the resting rectangle even when compact_ui has set a non-unit scale.
class StableButton extends Button:
	func _has_point(point: Vector2) -> bool:
		var rest: Vector2 = get_meta("ui_rest_scale", Vector2.ONE)
		var local := pivot_offset + (point - pivot_offset) * scale / rest
		return Rect2(Vector2.ZERO, size).has_point(local)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() or what == NOTIFICATION_DRAW and disabled:
			if has_meta("button_scale") or get_meta("ui_down", false):
				if has_meta("button_scale"):
					var effect: Tween = get_meta("button_scale")
					if effect.is_valid(): effect.kill()
					remove_meta("button_scale")
				set_meta("ui_down", false)
				scale = get_meta("ui_rest_scale", Vector2.ONE)
				if has_meta("feedback_icon"):
					var icon: Control = get_meta("feedback_icon").get_ref()
					if is_instance_valid(icon):
						if icon.has_meta("icon_feedback"):
							var previous: Tween = icon.get_meta("icon_feedback")
							if previous.is_valid(): previous.kill()
						icon.scale = Vector2.ONE
						icon.self_modulate = Color.WHITE

class WheelList extends ScrollContainer:
	var glide: Tween
	var destination := 0.0

	func _ready() -> void:
		visibility_changed.connect(stop_glide)
		for bar in [get_v_scroll_bar(),get_h_scroll_bar()]:
			bar.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.pressed: stop_glide())

	func stop_glide() -> void:
		if glide != null and glide.is_valid(): glide.kill()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
			var horizontal: bool = vertical_scroll_mode == SCROLL_MODE_DISABLED or event.shift_pressed or event.button_index in [MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]
			var bar: ScrollBar = get_h_scroll_bar() if horizontal else get_v_scroll_bar()
			var limit := maxf(0.0, bar.max_value - bar.page)
			if limit == 0.0 or not bar.visible: return
			var direction := 1.0 if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_RIGHT] else -1.0
			var step: float = direction * bar.page * .24 * (event.factor if event.factor > 0 else 1.0)
			if glide == null or not glide.is_running() or (destination - bar.value) * step < 0.0:
				destination = bar.value
			destination = clampf(destination + step, 0.0, limit)
			stop_glide()
			glide = create_tween()
			glide.tween_property(bar, "value", destination, .155).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			accept_event()
		elif event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey or event is InputEventPanGesture:
			stop_glide()

# Previously silent custom controls retain their original sound handlers.
static func control() -> Button:
	var button := StableButton.new()
	button.set_meta("quiet_click", true)
	bind_button(button)
	return button

static func button_feedback(button: Button, over: bool, down: bool) -> void:
	if not button.is_inside_tree(): return
	var rest: Vector2 = button.get_meta("ui_rest_scale", Vector2.ONE)
	var active := not button.disabled and over
	var pressed := active and down
	var duration := .058 if pressed else .12
	var hovering := active and not OS.has_feature("mobile")
	var factor := 1.0
	if pressed: factor = float(button.get_meta("press_scale", .97))
	elif hovering: factor = float(button.get_meta("hover_scale", 1.022))
	var tap: bool = not down and not button.disabled and button.get_meta("ui_down_frame", -1) == Engine.get_process_frames()
	if tap:
		button.scale = rest * float(button.get_meta("press_scale", .97))
	var target := rest * factor
	if button.scale != target or button.has_meta("button_scale") or button.has_meta("feedback_icon"):
		tween(button, "button_scale").tween_property(button, "scale", target, duration)
	if not button.has_meta("feedback_icon"): return
	var icon: Control = button.get_meta("feedback_icon").get_ref()
	if not is_instance_valid(icon): return
	var effect := tween(icon, "icon_feedback").set_parallel()
	if tap: icon.scale = Vector2.ONE * .954
	var tint := Color(1.14, 1.09, 1.02) if hovering else Color.WHITE
	effect.tween_property(icon, "self_modulate", Color(.9,.88,.85) if pressed else tint, duration)
	effect.tween_property(icon, "scale", Vector2.ONE * (.954 if pressed else (1.045 if hovering else 1.0)), duration)

static func bind_button(button: Button) -> void:
	if button.has_meta("motion_bound"): return
	button.set_meta("motion_bound",true)
	button.resized.connect(func(): button.pivot_offset = button.size * 0.5)
	button.pivot_offset = button.size * 0.5
	button.mouse_entered.connect(func(): button_feedback(button, true, button.get_meta("ui_down", false)))
	button.mouse_exited.connect(func(): button_feedback(button, false, false))
	button.focus_entered.connect(func(): button_feedback(button, true, button.get_meta("ui_down", false)))
	button.focus_exited.connect(func(): button_feedback(button, button.is_hovered(), false))
	button.button_down.connect(func():
		button.set_meta("ui_down", true)
		button.set_meta("ui_down_frame", Engine.get_process_frames())
		if not button.get_meta("quiet_click", false): sound(button, "ui")
		button_feedback(button, true, true))
	button.button_up.connect(func():
		button.set_meta("ui_down", false)
		button_feedback(button, button.is_hovered(), false))

static func bind_icon_feedback(button: Button, icon: Control) -> void:
	if not button.has_meta("motion_bound"):
		button.set_meta("quiet_click",true)
		bind_button(button)
	button.set_meta("hover_scale", 1.0)
	button.set_meta("press_scale", 1.0)
	button.set_meta("feedback_icon",weakref(icon))
	icon.resized.connect(func(): icon.pivot_offset = icon.size * .5)
	icon.pivot_offset = icon.size * .5
