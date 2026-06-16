class_name AutoFormatController
extends Node
## Debounced spacing normalizer trigger: a short quiet period after the last edit, it emits
## `format_due` so the shell can re-space the active line (see SpacingFormatter). Owns only
## the timing; the shell decides what to format. Toggle: `editor/auto_space` (default on).

signal format_due

const _DEBOUNCE_SECONDS := 0.6

var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = _DEBOUNCE_SECONDS
	_timer.timeout.connect(func() -> void: format_due.emit())
	add_child(_timer)

## Called on each edit; (re)starts the debounce while auto-spacing is enabled.
func request(_doc: EditorDocument = null) -> void:
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SPACE, true):
		_timer.start()
