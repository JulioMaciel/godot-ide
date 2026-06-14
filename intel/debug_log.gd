class_name DebugLog
## TEMPORARY diagnostic logger. Writes a flat log file so manual interactive tests
## can be inspected after the fact. Remove once completion is confirmed working.

const PATH := "C:/Users/User/Documents/Godot/godot-ide/_intel_debug.log"

static var _file: FileAccess
static var _enabled: bool = true

## Enable/disable logging (driven by the `debug/log_enabled` setting). Enabling
## truncates the log and writes a fresh session header.
static func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if enabled:
		_file = FileAccess.open(PATH, FileAccess.WRITE)
		line("[reset] %s" % Time.get_datetime_string_from_system())

static func line(text: String) -> void:
	if not _enabled:
		return
	if _file == null:
		_file = FileAccess.open(PATH, FileAccess.WRITE)
	if _file != null:
		_file.store_line(text)
		_file.flush()
