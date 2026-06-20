extends "res://tests/framework/test_case.gd"
## Covers ShortcutBinding — packing/unpacking a binding as either a keyboard combo or a mouse
## button, and the human-readable label for each.

func _key_event(keycode: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	return ev


func _mouse_event(button_index: int, pressed := true) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	ev.pressed = pressed
	return ev


func test_pack_mouse_button_sets_flag_bit() -> void:
	var packed := ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON1)
	assert_true(ShortcutBinding.is_mouse_button(packed))
	assert_eq(ShortcutBinding.mouse_button_of(packed), MOUSE_BUTTON_XBUTTON1)


func test_mouse_flag_does_not_collide_with_keycode_space() -> void:
	# The highest packed keycode Godot can produce (a keycode with every modifier bit set) must
	# still read as "not a mouse button".
	var max_keyish := KEY_CODE_MASK | KEY_MASK_SHIFT | KEY_MASK_ALT | KEY_MASK_META | KEY_MASK_CTRL | KEY_MASK_KPAD | KEY_MASK_GROUP_SWITCH
	assert_false(ShortcutBinding.is_mouse_button(max_keyish))


func test_is_mouse_button_false_for_zero() -> void:
	assert_false(ShortcutBinding.is_mouse_button(0))


func test_pack_event_for_key() -> void:
	var key := _key_event(KEY_S)
	key.ctrl_pressed = true
	assert_eq(ShortcutBinding.pack_event(key), KEY_S | KEY_MASK_CTRL)


func test_pack_event_for_bindable_mouse_button() -> void:
	var packed := ShortcutBinding.pack_event(_mouse_event(MOUSE_BUTTON_XBUTTON2))
	assert_eq(packed, ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON2))


func test_pack_event_rejects_unbindable_mouse_button() -> void:
	assert_eq(ShortcutBinding.pack_event(_mouse_event(MOUSE_BUTTON_LEFT)), 0)


func test_pack_event_ignores_mouse_button_release() -> void:
	assert_eq(ShortcutBinding.pack_event(_mouse_event(MOUSE_BUTTON_XBUTTON1, false)), 0)


func test_label_unbound() -> void:
	assert_eq(ShortcutBinding.label(0), "Unbound")


func test_label_keyboard_binding() -> void:
	assert_eq(ShortcutBinding.label(KEY_S | KEY_MASK_CTRL), OS.get_keycode_string(KEY_S | KEY_MASK_CTRL))


func test_label_mouse_buttons() -> void:
	assert_eq(ShortcutBinding.label(ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON1)), "Mouse Back Button")
	assert_eq(ShortcutBinding.label(ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON2)), "Mouse Forward Button")
