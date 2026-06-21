class_name ReturnTypeMenu
extends PopupMenu
## Right-click picker for a function's return type. Unlike the general EditorContextMenu it offers
## ONLY type entries (no nav / colour / convert items) — the shell shows it instead of the normal
## menu when the click lands on a `func … -> Type:` return type. Each entry carries a Callable the
## shell runs to apply the chosen type. Presentation/dispatch only.

var _actions: Array[Callable] = []

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)

## Populates and shows the picker at a screen position. `labels[i]` ↔ `colors[i]` ↔ `actions[i]`.
## PopupMenu can't tint item text per-row, so each type's syntax colour is shown as a leading swatch
## icon (the same colour cue the editor paints the token with) — see ColorSwatch.
func show_types(labels: Array[String], colors: PackedColorArray, actions: Array[Callable], screen_pos: Vector2i) -> void:
	clear()
	_actions = actions
	for i in labels.size():
		var color: Color = colors[i] if i < colors.size() else Color.WHITE
		add_icon_item(ColorSwatch.texture(color), labels[i], i)  # id == index into _actions
	reset_size()
	position = screen_pos
	popup()

func _on_id_pressed(id: int) -> void:
	if id >= 0 and id < _actions.size() and _actions[id].is_valid():
		_actions[id].call()
