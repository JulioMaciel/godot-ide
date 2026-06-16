class_name AutoSaveController
extends Node
## Debounced auto-save trigger: a short quiet period after the last edit, it emits
## `save_due` so the shell can persist modified documents. Owns only the timing;
## the shell decides what/how to save. Toggle: `editor/auto_save` (default on).

signal save_due

const _DEBOUNCE_SECONDS := 1.5

var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = _DEBOUNCE_SECONDS
	_timer.timeout.connect(func() -> void: save_due.emit())
	add_child(_timer)

## Called on each edit; (re)starts the debounce while auto-save is enabled.
func request(_doc: EditorDocument = null) -> void:
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, true):
		_timer.start()
