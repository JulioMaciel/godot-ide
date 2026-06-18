extends Node
## Persisted application settings backed by a ConfigFile at user://settings.cfg.
## Sole owner of settings I/O — other systems read typed getters / call typed setters.
## Registered as the `Settings` autoload singleton.

signal settings_changed(section: StringName, key: StringName)

const _CONFIG_PATH := "user://settings.cfg"

var _config := ConfigFile.new()

func _ready() -> void:
	var err := _config.load(_CONFIG_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Settings: failed to load %s (err %d)" % [_CONFIG_PATH, err])

func get_int(section: StringName, key: StringName, default_value: int) -> int:
	var value: int = _config.get_value(section, key, default_value)
	return value

func get_bool(section: StringName, key: StringName, default_value: bool) -> bool:
	var value: bool = _config.get_value(section, key, default_value)
	return value

func get_string(section: StringName, key: StringName, default_value: String) -> String:
	var value: String = _config.get_value(section, key, default_value)
	return value

func get_string_array(section: StringName, key: StringName, default_value: PackedStringArray) -> PackedStringArray:
	var value: PackedStringArray = _config.get_value(section, key, default_value)
	return value

func set_int(section: StringName, key: StringName, value: int) -> void:
	_store_value(section, key, value)

func set_bool(section: StringName, key: StringName, value: bool) -> void:
	_store_value(section, key, value)

func set_string(section: StringName, key: StringName, value: String) -> void:
	_store_value(section, key, value)

func set_string_array(section: StringName, key: StringName, value: PackedStringArray) -> void:
	_store_value(section, key, value)

func _store_value(section: StringName, key: StringName, value: Variant) -> void:
	_config.set_value(section, key, value)
	var err := _config.save(_CONFIG_PATH)
	if err != OK:
		push_warning("Settings: failed to save %s (err %d)" % [_CONFIG_PATH, err])
	settings_changed.emit(section, key)

## Drops an entire section (used to reset a group of related values, e.g. all syntax-colour overrides).
func erase_section(section: StringName) -> void:
	if not _config.has_section(section):
		return
	_config.erase_section(section)
	var err := _config.save(_CONFIG_PATH)
	if err != OK:
		push_warning("Settings: failed to save %s (err %d)" % [_CONFIG_PATH, err])
	settings_changed.emit(section, &"")
