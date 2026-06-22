class_name ShortcutDefaults
## Default keyboard bindings and display metadata for editor commands. Pure data: the
## ShortcutRegistry loads these, then layers the user's overrides on top. A binding is a
## packed "keycode with modifiers" int (see InputEventKey.get_keycode_with_modifiers()).

## Default binding per action: action StringName -> packed keycode + modifier mask.
static func bindings() -> Dictionary[StringName, int]:
	var defaults: Dictionary[StringName, int] = {}
	defaults[ShortcutActions.SAVE] = KEY_S | KEY_MASK_CTRL
	defaults[ShortcutActions.CLOSE_TAB] = KEY_W | KEY_MASK_CTRL
	defaults[ShortcutActions.REOPEN_CLOSED_TAB] = KEY_T | KEY_MASK_CTRL | KEY_MASK_SHIFT
	defaults[ShortcutActions.OPEN_FILE] = KEY_O | KEY_MASK_CTRL
	defaults[ShortcutActions.OPEN_FOLDER] = KEY_O | KEY_MASK_CTRL | KEY_MASK_SHIFT
	defaults[ShortcutActions.TRIGGER_COMPLETION] = KEY_SPACE | KEY_MASK_CTRL
	defaults[ShortcutActions.OPEN_SETTINGS] = KEY_COMMA | KEY_MASK_CTRL
	defaults[ShortcutActions.FIND] = KEY_F | KEY_MASK_CTRL
	defaults[ShortcutActions.GO_TO_DEFINITION] = KEY_F12
	defaults[ShortcutActions.FIND_IN_PROJECT] = KEY_F | KEY_MASK_CTRL | KEY_MASK_SHIFT
	defaults[ShortcutActions.RENAME] = KEY_F2
	defaults[ShortcutActions.TOGGLE_PROBLEMS] = KEY_M | KEY_MASK_CTRL | KEY_MASK_SHIFT
	defaults[ShortcutActions.QUICK_FIX] = KEY_PERIOD | KEY_MASK_CTRL
	defaults[ShortcutActions.SCAN_PROJECT] = KEY_B | KEY_MASK_CTRL | KEY_MASK_SHIFT
	defaults[ShortcutActions.TOGGLE_DOCS] = KEY_HOME | KEY_MASK_ALT
	defaults[ShortcutActions.TOGGLE_STRENUM] = KEY_E | KEY_MASK_CTRL | KEY_MASK_SHIFT
	# A key binding (rebindable here) in addition to the default double-tap-Ctrl gesture, which the
	# packed-keycode model can't express (a lone modifier isn't a keycode+mods) — see EditorShell.
	defaults[ShortcutActions.TOGGLE_COMMENT] = KEY_SLASH | KEY_MASK_CTRL
	defaults[ShortcutActions.NAVIGATE_BACK] = KEY_LEFT | KEY_MASK_ALT
	defaults[ShortcutActions.NAVIGATE_FORWARD] = KEY_RIGHT | KEY_MASK_ALT
	defaults[ShortcutActions.MOVE_LINE_UP] = KEY_UP | KEY_MASK_ALT
	defaults[ShortcutActions.MOVE_LINE_DOWN] = KEY_DOWN | KEY_MASK_ALT
	return defaults

## Actions in display order (drives the shortcuts list in the settings panel).
static func ordered_actions() -> Array[StringName]:
	var order: Array[StringName] = [
		ShortcutActions.SAVE,
		ShortcutActions.CLOSE_TAB,
		ShortcutActions.REOPEN_CLOSED_TAB,
		ShortcutActions.OPEN_FILE,
		ShortcutActions.OPEN_FOLDER,
		ShortcutActions.TRIGGER_COMPLETION,
		ShortcutActions.OPEN_SETTINGS,
		ShortcutActions.FIND,
		ShortcutActions.GO_TO_DEFINITION,
		ShortcutActions.FIND_IN_PROJECT,
		ShortcutActions.RENAME,
		ShortcutActions.TOGGLE_PROBLEMS,
		ShortcutActions.QUICK_FIX,
		ShortcutActions.SCAN_PROJECT,
		ShortcutActions.TOGGLE_DOCS,
		ShortcutActions.TOGGLE_STRENUM,
		ShortcutActions.TOGGLE_COMMENT,
		ShortcutActions.NAVIGATE_BACK,
		ShortcutActions.NAVIGATE_FORWARD,
		ShortcutActions.MOVE_LINE_UP,
		ShortcutActions.MOVE_LINE_DOWN,
	]
	return order

## Human-readable label for an action (shown in the panel).
static func label_of(action: StringName) -> String:
	match action:
		ShortcutActions.SAVE:
			return "Save"
		ShortcutActions.CLOSE_TAB:
			return "Close Tab"
		ShortcutActions.REOPEN_CLOSED_TAB:
			return "Reopen Closed Tab"
		ShortcutActions.OPEN_FILE:
			return "Open File"
		ShortcutActions.OPEN_FOLDER:
			return "Open Folder"
		ShortcutActions.TRIGGER_COMPLETION:
			return "Trigger Completion"
		ShortcutActions.OPEN_SETTINGS:
			return "Open Settings"
		ShortcutActions.FIND:
			return "Find / Replace"
		ShortcutActions.GO_TO_DEFINITION:
			return "Go to Definition"
		ShortcutActions.FIND_IN_PROJECT:
			return "Find in Project"
		ShortcutActions.RENAME:
			return "Rename Symbol"
		ShortcutActions.TOGGLE_PROBLEMS:
			return "Toggle Problems"
		ShortcutActions.QUICK_FIX:
			return "Quick Fix"
		ShortcutActions.SCAN_PROJECT:
			return "Scan Project"
		ShortcutActions.TOGGLE_DOCS:
			return "Toggle Docs Panel"
		ShortcutActions.TOGGLE_STRENUM:
			return "Toggle Strenum Panel"
		ShortcutActions.TOGGLE_COMMENT:
			return "Toggle Comment"
		ShortcutActions.NAVIGATE_BACK:
			return "Navigate Back"
		ShortcutActions.NAVIGATE_FORWARD:
			return "Navigate Forward"
		ShortcutActions.MOVE_LINE_UP:
			return "Move Line Up"
		ShortcutActions.MOVE_LINE_DOWN:
			return "Move Line Down"
	return String(action)
