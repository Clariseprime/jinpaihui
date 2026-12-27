extends RefCounted

const LEGACY_LIVE := "user://casino_save_v1.json"
const LEGACY_MANUAL := "user://casino_manual_slot.json"
const LIVE_FILE := "save01.json"
const MANUAL_FILE := "save02.json"

static func install_root(executable: String) -> String:
	var directory := executable.get_base_dir()
	var parent := directory.get_base_dir()
	if directory.get_file().to_lower() == "game" and FileAccess.file_exists(parent.path_join("manifest.json")):
		return parent
	return directory

static func prepare(directory: String, legacy_live: String, legacy_manual: String) -> bool:
	# Once either portable slot exists, the directory is authoritative.
	for name in [LIVE_FILE, MANUAL_FILE]:
		for suffix in ["", ".bak"]:
			if FileAccess.file_exists(directory.path_join(name + suffix)):
				return true
	if DirAccess.dir_exists_absolute(directory):
		# 只存在独立账号档时也已完成迁移，不退回其他目录。
		for file in DirAccess.get_files_at(directory):
			var candidate := file.trim_suffix(".bak")
			for slot in [LIVE_FILE, MANUAL_FILE]:
				var tag := candidate.trim_prefix(slot + ".")
				if tag != candidate and tag.length() == 64 and tag.is_valid_hex_number(false):
					return true
		# Only an empty placeholder can be replaced. Leave unrelated files intact.
		if DirAccess.remove_absolute(directory) != OK:
			return false

	var staging := "%s.migrating-%d-%d" % [directory, OS.get_process_id(), Time.get_ticks_usec()]
	if DirAccess.make_dir_absolute(staging) != OK:
		return false
	var copied: Array[String] = []
	var source_paths := [legacy_live, legacy_manual]
	var names := [LIVE_FILE, MANUAL_FILE]
	var complete := true
	for index in names.size():
		for suffix in ["", ".bak"]:
			var source: String = source_paths[index] + suffix
			if not FileAccess.file_exists(source):
				continue
			var destination := staging.path_join(names[index] + suffix)
			copied.append(destination)
			if DirAccess.copy_absolute(source, destination) != OK:
				complete = false
				break
		if not complete:
			break
	if complete and not DirAccess.dir_exists_absolute(directory) and DirAccess.rename_absolute(staging, directory) == OK:
		return true
	for path in copied:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(staging)
	return false
