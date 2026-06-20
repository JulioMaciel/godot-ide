class_name ShortcutBinding
extends RefCounted
## Packs/unpacks the single int ShortcutRegistry stores per action, so a binding can be either a
## keyboard combo (Godot's packed keycode-with-modifiers) or a mouse button — disambiguated by a
## flag bit well above the highest keycode-with-modifiers value Godot produces (its modifier mask
## tops out around bit 30), so the two binding kinds can never collide in the same int.

const MOUSE_FLAG := 1 << 32

## The only mouse buttons offered for binding — the side "Back"/"Forward" buttons most mice have
## spare. Left/Right/Middle/wheel already drive core editing (click-to-place-caret, context menus,
## scroll), so binding them as global shortcuts would hijack that.
const BINDABLE_MOUSE_BUTTONS: Array[int] = [MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]

static func pack_mouse_button(button_index: int) -> int:
	return MOUSE_FLAG | button_index

static func is_mouse_button(packed: int) -> bool:
	return packed != 0 and (packed & MOUSE_FLAG) != 0

static func mouse_button_of(packed: int) -> int:
	return packed & ~MOUSE_FLAG

## Packs a key event or a bindable mouse-button-down into the same binding space as
## `pack_mouse_button`/`InputEventKey.get_keycode_with_modifiers`; 0 for anything else (an
## unbindable mouse button, a mouse-button release, or any other event type) so it can never match
## a real binding. Mirrors the original key-only `match_action`: press/echo filtering for keys is
## the caller's job (e.g. `EditorShell._shortcut_input` already does this before matching).
static func pack_event(event: InputEvent) -> int:
	if event is InputEventKey:
		return (event as InputEventKey).get_keycode_with_modifiers()
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index in BINDABLE_MOUSE_BUTTONS:
			return pack_mouse_button(mouse.button_index)
	return 0

## Human-readable accelerator text for a packed binding, e.g. "Ctrl+S" or "Mouse Back Button".
static func label(packed: int) -> String:
	if packed == 0:
		return "Unbound"
	if is_mouse_button(packed):
		match mouse_button_of(packed):
			MOUSE_BUTTON_XBUTTON1:
				return "Mouse Back Button"
			MOUSE_BUTTON_XBUTTON2:
				return "Mouse Forward Button"
			_:
				return "Mouse Button"
	return OS.get_keycode_string(packed)
