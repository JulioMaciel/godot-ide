class_name SessionStore
extends RefCounted
## Persists the editing session (open files, active file, per-file caret) to a
## ConfigFile so the IDE restores tabs and cursor positions on next launch.

const _PATH := "user://session.cfg"
const _SECTION := &"session"
const _K_OPEN := &"open_files"
const _K_ACTIVE := &"active_file"
const _K_CARETS := &"carets"

var _config := ConfigFile.new()

func load_session() -> void:
	_config.load(_PATH)

func open_files() -> PackedStringArray:
	var value: PackedStringArray = _config.get_value(_SECTION, _K_OPEN, PackedStringArray())
	return value

func active_file() -> String:
	var value: String = _config.get_value(_SECTION, _K_ACTIVE, "")
	return value

func caret_of(path: String) -> Vector2i:
	var carets: Dictionary = _config.get_value(_SECTION, _K_CARETS, {})
	var caret: Vector2i = carets.get(path, Vector2i.ZERO)
	return caret

func save(open_paths: PackedStringArray, active_path: String, carets: Dictionary) -> void:
	_config.set_value(_SECTION, _K_OPEN, open_paths)
	_config.set_value(_SECTION, _K_ACTIVE, active_path)
	_config.set_value(_SECTION, _K_CARETS, carets)
	_config.save(_PATH)
