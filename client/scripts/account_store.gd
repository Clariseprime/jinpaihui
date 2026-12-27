extends RefCounted

# 正式游戏只在内存交接快照。会话索引与测试路径仍走文件。
static var live: Dictionary = {}

# Try the backup only after decoding or semantic validation fails on the primary.
static func first_valid(path: String, accept: Callable) -> Dictionary:
	if path.begins_with("cloud://"):
		if live.has(path) and accept.call(live[path].duplicate(true)):
			return {"data":live[path].duplicate(true),"backup":false}
		return {}
	for file in [path, path + ".bak"]:
		if not FileAccess.file_exists(file):
			continue
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(file)) != OK:
			continue
		if parser.data is Dictionary and accept.call(parser.data):
			return {"data": parser.data, "backup": file != path}
	return {}

static func write(path: String, data: Dictionary, preserve_backup: bool = false) -> bool:
	if path.begins_with("cloud://"):
		if path != "cloud://live":
			return false
		live[path] = data.duplicate(true)
		return true
	return preload("res://scripts/snapshot_writer.gd").write_snapshot(path, data, preserve_backup)
