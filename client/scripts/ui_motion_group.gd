extends RefCounted

# Bound to a single view. Avoid allocating a filtered array on every frame.
var _running: Array[Tween] = []
var _paused := false

func track(motion: Tween) -> void:
	_running.append(motion)
	if _paused:
		motion.pause()

func sync(paused: bool) -> void:
	for i in range(_running.size() - 1, -1, -1):
		var motion := _running[i]
		if not motion.is_valid():
			_running.remove_at(i)
		elif paused != _paused:
			if paused:
				motion.pause()
			else:
				motion.play()
	_paused = paused

func clear() -> void:
	for motion in _running:
		if motion.is_valid():
			motion.kill()
	_running.clear()
	_paused = false
