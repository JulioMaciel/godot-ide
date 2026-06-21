class_name FolderColorStore
## Persists user folder-colour overrides (project-tree folder rows) in Settings section `file_tree`,
## key `folder_colors` — a JSON-encoded absolute-path -> hex-colour Dictionary. All static (reads/
## writes the Settings autoload). Mirrors SyntaxColorStore's transient preview layer so a colour-picker
## drag can be shown live without committing to disk.

static var _preview_path: String = ""
static var _preview_color: Color = Color.WHITE

static func set_preview(path: String, color: Color) -> void:
	_preview_path = path
	_preview_color = color

static func clear_preview() -> void:
	_preview_path = ""

static func _is_previewing(path: String) -> bool:
	return not _preview_path.is_empty() and path == _preview_path

static func has_color(path: String) -> bool:
	if _is_previewing(path):
		return true
	return _load().has(path)

static func color_of(path: String) -> Color:
	if _is_previewing(path):
		return _preview_color
	var colors := _load()
	if colors.has(path):
		return Color.html(colors[path])
	return Color.WHITE

static func set_color(path: String, color: Color) -> void:
	var colors := _load()
	colors[path] = color.to_html(false)
	_save(colors)

static func clear(path: String) -> void:
	var colors := _load()
	if colors.has(path):
		colors.erase(path)
		_save(colors)

static func _load() -> Dictionary[String, String]:
	var raw := Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FOLDER_COLORS, "")
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var colors: Dictionary[String, String] = {}
		for path: String in (parsed as Dictionary).keys():
			colors[path] = (parsed as Dictionary)[path]
		return colors
	return {}

static func _save(colors: Dictionary[String, String]) -> void:
	Settings.set_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FOLDER_COLORS, JSON.stringify(colors))
