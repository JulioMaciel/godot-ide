class_name QuickFixMenu
extends PopupMenu
## A tiny popup listing the available Quick Fix (Ctrl+.) options at the caret. Presentation only:
## the shell supplies the labels and applies the chosen option. Emits the picked index.

signal chosen(index: int)

func _ready() -> void:
	index_pressed.connect(_on_index_pressed)

## Populates and shows the menu at a screen position; no-op for an empty list.
func show_options(labels: PackedStringArray, screen_pos: Vector2i) -> void:
	clear()
	if labels.is_empty():
		return
	for label in labels:
		add_item(label)
	reset_size()
	position = screen_pos
	popup()

func _on_index_pressed(index: int) -> void:
	chosen.emit(index)
