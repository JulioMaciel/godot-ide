class_name TabLabelModeStore
## Persists the per-file tab label mode in Settings section `file_tree`, key `tab_label_modes` — a
## JSON-encoded absolute-path -> mode-int Dictionary (the modes are TabLabelFormatter.Mode). All static
## (reads/writes the Settings autoload). Mirrors FolderColorStore's shape; read by TabStrip's `_title_for`.

## The mode a file with no stored override gets — keeps current behaviour (a file with no icon shows
## just its name, while a file that later gets an icon shows icon + name).
const DEFAULT_MODE := TabLabelFormatter.Mode.BOTH

static func mode_of(path: String) -> int:
	var modes := _load()
	return modes[path] if modes.has(path) else DEFAULT_MODE

static func set_mode(path: String, mode: int) -> void:
	var modes := _load()
	modes[path] = mode
	_save(modes)

static func clear(path: String) -> void:
	var modes := _load()
	if modes.has(path):
		modes.erase(path)
		_save(modes)

## Migrates a mode from `src` to `dest` (a file move/rename), keeping the user's choice attached.
static func rename(src: String, dest: String) -> void:
	var modes := _load()
	if not modes.has(src):
		return
	modes[dest] = modes[src]
	modes.erase(src)
	_save(modes)

static func _load() -> Dictionary[String, int]:
	var raw := Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.TAB_LABEL_MODES, "")
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var modes: Dictionary[String, int] = {}
		for path: String in (parsed as Dictionary).keys():
			modes[path] = int((parsed as Dictionary)[path])
		return modes
	return {}

static func _save(modes: Dictionary[String, int]) -> void:
	Settings.set_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.TAB_LABEL_MODES, JSON.stringify(modes))
