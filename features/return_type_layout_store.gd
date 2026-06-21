class_name ReturnTypeLayoutStore
## Persists the return-type picker layout as a JSON string in Settings (SECTION_EDITOR /
## RETURN_TYPE_LAYOUT). Parallels SyntaxColorStore: all static, with the Settings autoload as the
## single I/O owner. Encoding/decoding + the default fallback live in ReturnTypeLayout.

## The stored layout (default when unset or unparseable).
static func current() -> Array:
	return ReturnTypeLayout.from_json(
		Settings.get_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.RETURN_TYPE_LAYOUT, ""))

static func save(layout: Array) -> void:
	Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.RETURN_TYPE_LAYOUT,
		ReturnTypeLayout.to_json(layout))

## Back to the default layout (clears the override).
static func reset() -> void:
	Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.RETURN_TYPE_LAYOUT, "")
