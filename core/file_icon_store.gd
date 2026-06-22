class_name FileIconStore
## Persists per-file emoji icons in Settings section `file_tree`, key `file_icons` — a JSON-encoded
## absolute-path -> emoji-string Dictionary. All static (reads/writes the Settings autoload). Mirrors
## FolderColorStore's shape; surfaced on tabs (TabStrip) and file-tree rows (ProjectFileTree).

static func has_icon(path: String) -> bool:
	return _load().has(path)

static func icon_of(path: String) -> String:
	var icons := _load()
	return icons[path] if icons.has(path) else ""

static func set_icon(path: String, icon: String) -> void:
	var icons := _load()
	if icon.is_empty():
		if not icons.has(path):
			return
		icons.erase(path)
	else:
		icons[path] = icon
	_save(icons)

static func clear(path: String) -> void:
	var icons := _load()
	if icons.has(path):
		icons.erase(path)
		_save(icons)

## Migrates an icon from `src` to `dest` (a file move/rename), keeping the user's choice attached.
static func rename(src: String, dest: String) -> void:
	var icons := _load()
	if not icons.has(src):
		return
	icons[dest] = icons[src]
	icons.erase(src)
	_save(icons)

static func _load() -> Dictionary[String, String]:
	var raw := Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FILE_ICONS, "")
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var icons: Dictionary[String, String] = {}
		for path: String in (parsed as Dictionary).keys():
			icons[path] = str((parsed as Dictionary)[path])
		return icons
	return {}

static func _save(icons: Dictionary[String, String]) -> void:
	Settings.set_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FILE_ICONS, JSON.stringify(icons))
