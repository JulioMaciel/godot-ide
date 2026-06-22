extends "res://tests/framework/test_case.gd"
## Covers ShortcutDefaults — the default keybindings + display metadata (pure data the registry
## layers user overrides on top of).


func test_default_bindings() -> void:
	var b := ShortcutDefaults.bindings()
	assert_eq(b[ShortcutActions.SAVE], KEY_S | KEY_MASK_CTRL)
	assert_eq(b[ShortcutActions.GO_TO_DEFINITION], KEY_F12)
	assert_eq(b[ShortcutActions.FIND_IN_PROJECT], KEY_F | KEY_MASK_CTRL | KEY_MASK_SHIFT)


func test_trigger_completion_is_rebindable() -> void:
	# Force-completion (Ctrl+Space) is registry-driven, not hardcoded: it must carry a default
	# binding, sit in the ordered list, and have a label.
	var b := ShortcutDefaults.bindings()
	assert_eq(b[ShortcutActions.TRIGGER_COMPLETION], KEY_SPACE | KEY_MASK_CTRL)
	assert_has(ShortcutDefaults.ordered_actions(), ShortcutActions.TRIGGER_COMPLETION)
	assert_eq(ShortcutDefaults.label_of(ShortcutActions.TRIGGER_COMPLETION), "Trigger Completion")


func test_every_ordered_action_has_binding_and_label() -> void:
	var b := ShortcutDefaults.bindings()
	for action in ShortcutDefaults.ordered_actions():
		assert_has(b, action)
		assert_ne(ShortcutDefaults.label_of(action), String(action))  # a real label, not the fallback


func test_ordered_actions_starts_with_save() -> void:
	var order := ShortcutDefaults.ordered_actions()
	assert_eq(order.size(), ShortcutDefaults.bindings().size())
	assert_eq(order[0], ShortcutActions.SAVE)


func test_labels() -> void:
	assert_eq(ShortcutDefaults.label_of(ShortcutActions.SAVE), "Save")
	assert_eq(ShortcutDefaults.label_of(ShortcutActions.GO_TO_DEFINITION), "Go to Definition")
