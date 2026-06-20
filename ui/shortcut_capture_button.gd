class_name ShortcutCaptureButton
extends Button
## A button that captures a keyboard combo or a side mouse button (Mouse 4/5 — see
## ShortcutBinding.BINDABLE_MOUSE_BUTTONS). Click to arm ("Press a shortcut…"); the next qualifying
## key combo or mouse-button press is emitted as a packed binding. Escape cancels. Knows nothing
## about which action it binds — the panel wires that up.

signal captured(packed: int)

const _ARMED_TEXT := "Press a shortcut…"
const _MODIFIER_KEYS: Array[int] = [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]

var _armed: bool = false
var _idle_text: String = ""

func _ready() -> void:
	toggle_mode = false
	focus_mode = Control.FOCUS_ALL
	pressed.connect(_arm)

## Sets the resting label (the current binding); ignored while capturing.
func set_display(text: String) -> void:
	_idle_text = text
	if not _armed:
		self.text = text

func _arm() -> void:
	_armed = true
	text = _ARMED_TEXT
	grab_focus()

func _gui_input(event: InputEvent) -> void:
	if not _armed:
		return
	if event is InputEventKey:
		_handle_key(event as InputEventKey)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)

func _handle_key(key: InputEventKey) -> void:
	if not key.pressed or key.echo:
		return
	accept_event()
	if key.keycode == KEY_ESCAPE:
		_disarm()
		return
	if key.keycode in _MODIFIER_KEYS:
		return  # a bare modifier; keep waiting for the real key
	# Require a non-shift modifier so a bare key can't shadow typing — except function
	# keys (F1–F12), which are safe to bind on their own (e.g. F12, F2).
	var is_function_key := key.keycode >= KEY_F1 and key.keycode <= KEY_F12
	if not is_function_key and not (key.ctrl_pressed or key.alt_pressed or key.meta_pressed):
		return
	var packed := key.get_keycode_with_modifiers()
	_disarm()
	captured.emit(packed)

## Left/Right/Middle/wheel are left alone (they drive core editing elsewhere) — only the spare side
## buttons (Mouse 4/5) are bindable, per ShortcutBinding.BINDABLE_MOUSE_BUTTONS.
func _handle_mouse_button(mouse: InputEventMouseButton) -> void:
	if not mouse.pressed or not (mouse.button_index in ShortcutBinding.BINDABLE_MOUSE_BUTTONS):
		return
	accept_event()
	_disarm()
	captured.emit(ShortcutBinding.pack_mouse_button(mouse.button_index))

func _disarm() -> void:
	_armed = false
	text = _idle_text
