class_name ShortcutRegistry
extends RefCounted
## Single source of truth for editor shortcuts — a binding is a key combo OR a mouse button (see
## ShortcutBinding). Loads the defaults, applies the user's overrides (persisted via Settings under
## the `shortcuts` section), and answers "which action does this event trigger?". Rebinding here
## persists + notifies, so the shell (matching) and the settings panel (display) stay decoupled.

signal binding_changed(action: StringName)

var _bindings: Dictionary[StringName, int] = {}

func _init() -> void:
	_bindings = ShortcutDefaults.bindings()
	for action in _bindings:
		var stored := Settings.get_int(SettingsKeys.SECTION_SHORTCUTS, action, 0)
		if stored != 0:
			_bindings[action] = stored

## Returns the action whose binding matches this key or mouse-button event, or &"" if none.
func match_action(event: InputEvent) -> StringName:
	var packed := ShortcutBinding.pack_event(event)
	if packed == 0:
		return &""
	for action in _bindings:
		if _bindings[action] == packed:
			return action
	return &""

## Packed binding currently bound to an action (0 = unbound).
func binding_of(action: StringName) -> int:
	var packed: int = _bindings.get(action, 0)
	return packed

## Human-readable accelerator text, e.g. "Ctrl+S" or "Mouse Back Button" (or "Unbound").
func display_of(action: StringName) -> String:
	var packed: int = _bindings.get(action, 0)
	return ShortcutBinding.label(packed)

## Assigns a new binding and persists it.
func rebind(action: StringName, packed: int) -> void:
	_bindings[action] = packed
	Settings.set_int(SettingsKeys.SECTION_SHORTCUTS, action, packed)
	binding_changed.emit(action)

## Restores an action to its default binding.
func reset(action: StringName) -> void:
	var default_packed: int = ShortcutDefaults.bindings().get(action, 0)
	rebind(action, default_packed)
