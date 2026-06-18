class_name PopupWindow
extends Window
## Base for small modal dialogs (Rename, Settings, …). Plain `Window` does NOT close on
## Escape the way `AcceptDialog`/`PopupMenu` do natively — this fills that gap so every
## dialog built on it gets Esc-to-close for free.

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
