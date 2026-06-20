extends "res://tests/framework/settings_test_case.gd"
## Covers ShortcutRegistry — defaults + user-override layering, match_action, rebind/reset, and
## the binding_changed signal. Runs against an isolated temp Settings config (no overrides at
## start, so the defaults are in effect).

var _registry: ShortcutRegistry
var _changed_action: StringName = &""


func before_test() -> void:
	super.before_test()              # isolate Settings first (empty config)
	_registry = ShortcutRegistry.new()  # _init reads overrides -> none -> defaults
	_changed_action = &""


func _key_event(packed: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = packed & KEY_CODE_MASK
	ev.ctrl_pressed = bool(packed & KEY_MASK_CTRL)
	ev.shift_pressed = bool(packed & KEY_MASK_SHIFT)
	ev.alt_pressed = bool(packed & KEY_MASK_ALT)
	return ev


func test_defaults_in_effect_without_overrides() -> void:
	assert_eq(_registry.binding_of(ShortcutActions.SAVE), KEY_S | KEY_MASK_CTRL)


## The headline guarantee: EVERY custom-feature shortcut's default key combo resolves back to
## its action. If a shortcut were missing, mis-keyed, or unmatchable, this fails.
func test_every_default_shortcut_round_trips() -> void:
	for action in ShortcutDefaults.ordered_actions():
		var packed := _registry.binding_of(action)
		assert_ne(packed, 0, "no default binding for %s" % action)
		assert_eq(_registry.match_action(_key_event(packed)), action, "round-trip failed for %s" % action)


## No two shortcuts may share a key combo, or match_action would be ambiguous.
func test_default_bindings_are_unique() -> void:
	var seen: Dictionary[int, StringName] = {}
	for action in ShortcutDefaults.bindings():
		var packed: int = ShortcutDefaults.bindings()[action]
		assert_false(seen.has(packed), "duplicate binding for %s and %s" % [action, seen.get(packed, &"")])
		seen[packed] = action


## Every bound action appears in the display order (the settings panel lists them all).
func test_ordered_actions_covers_every_binding() -> void:
	var ordered := ShortcutDefaults.ordered_actions()
	assert_eq(ordered.size(), ShortcutDefaults.bindings().size())
	for action in ShortcutDefaults.bindings():
		assert_true(action in ordered, "%s missing from ordered_actions" % action)


func test_match_action_resolves_default_binding() -> void:
	assert_eq(_registry.match_action(_key_event(KEY_S | KEY_MASK_CTRL)), ShortcutActions.SAVE)
	assert_eq(_registry.match_action(_key_event(KEY_J)), &"")  # unbound


func test_display_of() -> void:
	assert_eq(_registry.display_of(ShortcutActions.SAVE), OS.get_keycode_string(KEY_S | KEY_MASK_CTRL))


func test_rebind_updates_binding_and_emits_signal() -> void:
	_registry.binding_changed.connect(func(a: StringName) -> void: _changed_action = a)
	_registry.rebind(ShortcutActions.SAVE, KEY_K | KEY_MASK_CTRL)
	assert_eq(_registry.binding_of(ShortcutActions.SAVE), KEY_K | KEY_MASK_CTRL)
	assert_eq(_changed_action, ShortcutActions.SAVE)


func test_rebind_persists_across_instances() -> void:
	_registry.rebind(ShortcutActions.SAVE, KEY_K | KEY_MASK_CTRL)
	var fresh := ShortcutRegistry.new()  # re-reads the (isolated) Settings overrides
	assert_eq(fresh.binding_of(ShortcutActions.SAVE), KEY_K | KEY_MASK_CTRL)


func test_reset_restores_default() -> void:
	_registry.rebind(ShortcutActions.SAVE, KEY_K | KEY_MASK_CTRL)
	_registry.reset(ShortcutActions.SAVE)
	assert_eq(_registry.binding_of(ShortcutActions.SAVE), KEY_S | KEY_MASK_CTRL)


func _mouse_event(button_index: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button_index
	ev.pressed = true
	return ev


func test_rebind_to_mouse_button_then_match_action_resolves() -> void:
	_registry.rebind(ShortcutActions.NAVIGATE_BACK, ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON1))
	assert_eq(_registry.match_action(_mouse_event(MOUSE_BUTTON_XBUTTON1)), ShortcutActions.NAVIGATE_BACK)
	# The action's old keyboard default no longer matches once it's rebound to the mouse button.
	assert_ne(_registry.match_action(_key_event(KEY_LEFT | KEY_MASK_ALT)), ShortcutActions.NAVIGATE_BACK)


func test_display_of_mouse_button_binding() -> void:
	_registry.rebind(ShortcutActions.NAVIGATE_FORWARD, ShortcutBinding.pack_mouse_button(MOUSE_BUTTON_XBUTTON2))
	assert_eq(_registry.display_of(ShortcutActions.NAVIGATE_FORWARD), "Mouse Forward Button")
