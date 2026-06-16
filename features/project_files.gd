class_name ProjectFiles
## Pure helper: lists the project's GDScript files (recursive, skipping `.`-dirs). Shared by
## rename (and available to any project-wide operation). No state.

const SCRIPT_EXT := "gd"

static func gd_files(root_dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not root_dir.is_empty():
		_collect(root_dir, out)
	return out

static func _collect(dir_path: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect(full, out)
			elif entry.get_extension() == SCRIPT_EXT:
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
