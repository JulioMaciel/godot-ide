class_name TabContextMenu
extends PopupMenu
## Right-click menu for a tab: pin/unpin and the close-group actions. Presentation only — the shell
## supplies the clicked path + its pinned state and performs the action when one is chosen.

enum Action { PIN, CLOSE, CLOSE_OTHERS, CLOSE_RIGHT, CLOSE_ALL }

signal action_chosen(action: Action, path: String)

var _path: String = ""

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)

func show_for(path: String, pinned: bool, screen_pos: Vector2i) -> void:
	_path = path
	clear()
	add_item("Unpin" if pinned else "Pin", Action.PIN)
	add_separator()
	add_item("Close", Action.CLOSE)
	add_item("Close Others", Action.CLOSE_OTHERS)
	add_item("Close to the Right", Action.CLOSE_RIGHT)
	add_item("Close All", Action.CLOSE_ALL)
	reset_size()
	position = screen_pos
	popup()

func _on_id_pressed(id: int) -> void:
	action_chosen.emit(id as Action, _path)
