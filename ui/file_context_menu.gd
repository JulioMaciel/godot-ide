class_name FileContextMenu
extends PopupMenu
## Right-click menu for a file/folder row in the project tree: open / rename / delete / new file /
## hide. Presentation only — the shell supplies the clicked path + its kind/hidden state and
## performs the chosen action.

enum Action { OPEN, RENAME, DELETE, NEW_FILE, TOGGLE_HIDE, SET_FOLDER_COLOR, RESET_FOLDER_COLOR }

signal action_chosen(action: Action, path: String)

var _path: String = ""

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)

## `is_dir` trims the menu to what makes sense for a folder (no Open/Rename/Delete yet) and adds the
## folder-colour entries; `is_hidden` swaps the Hide entry for "Show in Tree" (mirrors TabContextMenu's
## Pin/Unpin toggle pattern); `has_color` only applies to a folder and adds a "Reset" entry.
func show_for(path: String, screen_pos: Vector2i, is_dir: bool, is_hidden: bool, has_color: bool = false) -> void:
	_path = path
	clear()
	if is_dir:
		add_item("New File…", Action.NEW_FILE)
		add_separator()
		add_item("Set Folder Colour…", Action.SET_FOLDER_COLOR)
		if has_color:
			add_item("Reset Folder Colour", Action.RESET_FOLDER_COLOR)
	else:
		add_item("Open", Action.OPEN)
		add_separator()
		add_item("Rename…", Action.RENAME)
		add_item("Delete", Action.DELETE)
		add_separator()
		add_item("New File…", Action.NEW_FILE)
	add_separator()
	add_item("Show in Tree" if is_hidden else "Hide", Action.TOGGLE_HIDE)
	reset_size()
	position = screen_pos
	popup()

func _on_id_pressed(id: int) -> void:
	action_chosen.emit(id as Action, _path)
