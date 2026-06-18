class_name HiddenPathsStore
## Persists user-hidden file/folder paths (project-tree visual filter) in Settings section
## `file_tree`, key `hidden_paths`. All static (reads/writes the Settings autoload).

static func hidden_paths() -> PackedStringArray:
	return Settings.get_string_array(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.HIDDEN_PATHS, PackedStringArray())

static func is_hidden(path: String) -> bool:
	return hidden_paths().has(path)

static func hide(path: String) -> void:
	var paths := hidden_paths()
	if not paths.has(path):
		paths.append(path)
		Settings.set_string_array(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.HIDDEN_PATHS, paths)

static func unhide(path: String) -> void:
	var paths := hidden_paths()
	var idx := paths.find(path)
	if idx != -1:
		paths.remove_at(idx)
		Settings.set_string_array(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.HIDDEN_PATHS, paths)
