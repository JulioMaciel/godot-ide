extends "res://tests/framework/node_test_case.gd"
## Covers ShortcutCaptureButton — arming on click, capturing a key combo or a side mouse button
## (Mouse 4/5), and Escape cancelling. The bug this guards: mouse-button presses used to be
## silently ignored while armed (the listener only ever looked at InputEventKey).

var _button: ShortcutCaptureButton
var _captured_packed: int = -1


func before_test() -> void:
	super.before_test()
	_button = ShortcutCaptureButton.new()
	_mount(_button)
	_button.set_display("Ctrl+S")
	_captured_packed = -1
	_button.captured.connect(func(packed: int) -> void: _captured_packed = packed)


func _key_event(keycode: int, with_ctrl := true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ev.ctrl_pressed = with_ctrl
	return ev


func _mouse_event(button_index: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	ev.pressed = true
	return ev


func test_unarmed_button_ignores_input() -> void:
	_button._gui_input(_mouse_event(MOUSE_BUTTON_XBUTTON1))
	assert_eq(_captured_packed, -1)


func test_clicking_arms_and_shows_prompt() -> void:
	_button.pressed.emit()
	assert_eq(_button.text, "Press a shortcut…")


func test_mouse_back_button_is_captured_while_armed() -> void:
	_button.pressed.emit()
	_button._gui_input(_mouse_event(MOUSE_BUTTON_XBUTTON1))
	assert_eq(_captured_packed, ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON1))
	assert_eq(_button.text, "Ctrl+S")  # disarmed back to the idle label (set_display wasn't called again)


func test_mouse_forward_button_is_captured_while_armed() -> void:
	_button.pressed.emit()
	_button._gui_input(_mouse_event(MOUSE_BUTTON_XBUTTON2))
	assert_eq(_captured_packed, ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON2))


func test_left_click_is_not_capturable() -> void:
	_button.pressed.emit()
	_button._gui_input(_mouse_event(MOUSE_BUTTON_LEFT))
	assert_eq(_captured_packed, -1)
	assert_eq(_button.text, "Press a shortcut…")  # still armed, waiting


func test_key_combo_still_captured_while_armed() -> void:
	_button.pressed.emit()
	_button._gui_input(_key_event(KEY_K))
	assert_eq(_captured_packed, KEY_K | KEY_MASK_CTRL)


func test_escape_disarms_without_capturing() -> void:
	_button.pressed.emit()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_button._gui_input(esc)
	assert_eq(_captured_packed, -1)
	assert_eq(_button.text, "Ctrl+S")
