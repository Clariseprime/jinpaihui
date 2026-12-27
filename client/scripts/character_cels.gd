extends AtlasTexture

const CELL := Vector2i(334, 380)
const NAMES := ["展掌欠身", "整理领口", "展掌迎宾", "抬手招呼"]
const DURATIONS := [5.8, 6.2, 6.0, 5.6]
const STARTS := [1.85, 2.05, 1.75, 1.70]
const FPS := 30.0
const FRAME_COUNTS := [38, 41, 41, 34]
const COLUMNS := 7

var character_index := 0
var frame := -1
var cache_atlases := false
var cached_atlases: Dictionary[int, Texture2D] = {}

func load_character(index: int) -> void:
	if atlas == null or character_index != index:
		var source := cached_atlases.get(index) as Texture2D
		if source == null:
			source = load("res://assets/character_select/cel_%d_30.png" % index) as Texture2D
			if cache_atlases and source != null:
				cached_atlases[index] = source
		atlas = source
	character_index = index
	filter_clip = true
	frame = -1
	show_time(0.0)

func show_time(time: float) -> bool:
	var elapsed := fposmod(time, DURATIONS[character_index]) - float(STARTS[character_index])
	var next := floori(elapsed * FPS)
	if next < 0 or next >= FRAME_COUNTS[character_index]:
		next = 0
	if next == frame:
		return false
	frame = next
	var top_left := Vector2i(frame % COLUMNS, frame / COLUMNS) * CELL
	region = Rect2(Vector2(top_left), Vector2(CELL))
	return true
