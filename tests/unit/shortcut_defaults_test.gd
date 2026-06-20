extends "res://tests/framework/test_case.gd"
## Covers ShortcutDefaults — the default keybindings + display metadata (pure data the registry
## layers user overrides on top of).


func test_default_bindings() -> void:
	var b := ShortcutDefaults.bindings()
	assert_eq(b[ShortcutActions.SAVE], KEY_S | KEY_MASK_CTRL)
	assert_eq(b[ShortcutActions.GO_TO_DEFINITION], KEY_F12)
	assert_eq(b[ShortcutActions.FIND_IN_PROJECT], KEY_F | KEY_MASK_CTRL | KEY_MASK_SHIFT)


func test_ordered_actions_starts_with_save() -> void:
	var order := ShortcutDefaults.ordered_actions()
	assert_eq(order.size(), ShortcutDefaults.bindings().size())
	assert_eq(order[0], ShortcutActions.SAVE)


func test_labels() -> void:
	assert_eq(ShortcutDefaults.label_of(ShortcutActions.SAVE), "Save")
	assert_eq(ShortcutDefaults.label_of(ShortcutActions.GO_TO_DEFINITION), "Go to Definition")
