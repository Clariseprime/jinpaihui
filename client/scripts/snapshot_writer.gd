extends RefCounted

# The caller decides when a successful save may publish rewards and receipts.
static func write_snapshot(path: String, data: Dictionary, preserve_backup: bool = false) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "", true, true))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		return false
	var had_current := FileAccess.file_exists(path)
	var previous := path + ".bak"
	if preserve_backup:
		previous = "%s.damaged-%d-%d" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	if had_current:
		if DirAccess.rename_absolute(path, previous) != OK:
			return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		if had_current:
			var rollback := DirAccess.rename_absolute(previous, path)
			if rollback != OK:
				push_error("Save rollback failed (%s). Retained %s and %s.tmp" % [error_string(rollback), previous.get_file(), path.get_file()])
		return false
	return true
