class_name ProjectFileTree
extends Tree
## File dock: shows the opened project folder, filtered to GDScript files.
## Translates mouse buttons into open intents; knows nothing about tabs.

## How a file should be opened (the shell decides the tab behaviour).
enum Mode { PREVIEW, NEW_TAB, FOCUS_OR_OPEN }

signal file_requested(path: String, mode: int)

const SCRIPT_EXT := "gd"

var _root_dir: String = ""

func _ready() -> void:
	hide_root = true
	allow_rmb_select = true
	item_activated.connect(_on_item_activated)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	var item := get_item_at_position(mb.position)
	if item == null:
		return
	var path := _path_of(item)
	if path.is_empty():
		return  # a folder/root row — let the Tree expand/collapse it
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			if not mb.double_click:  # double-click is handled by item_activated (NEW_TAB)
				file_requested.emit(path, Mode.PREVIEW)
		MOUSE_BUTTON_MIDDLE:
			file_requested.emit(path, Mode.NEW_TAB)
			accept_event()
		MOUSE_BUTTON_RIGHT:
			file_requested.emit(path, Mode.FOCUS_OR_OPEN)
			accept_event()

func set_root(dir: String) -> void:
	_root_dir = dir
	_rebuild()

func root_dir() -> String:
	return _root_dir

func _rebuild() -> void:
	clear()
	if _root_dir.is_empty():
		return
	var root := create_item()
	root.set_text(0, _root_dir.get_file())
	_populate(root, _root_dir)

func _populate(parent: TreeItem, dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				var branch := create_item(parent)
				branch.set_text(0, entry)
				branch.set_selectable(0, false)
				_populate(branch, full)
			elif entry.get_extension() == SCRIPT_EXT:
				var leaf := create_item(parent)
				leaf.set_text(0, entry)
				leaf.set_metadata(0, full)
		entry = dir.get_next()
	dir.list_dir_end()

func _on_item_activated() -> void:  # double-click / Enter -> permanent tab
	var selected := get_selected()
	if selected == null:
		return
	var path := _path_of(selected)
	if not path.is_empty():
		file_requested.emit(path, Mode.NEW_TAB)

func _path_of(item: TreeItem) -> String:
	var meta_value: Variant = item.get_metadata(0)
	if typeof(meta_value) == TYPE_STRING:
		return meta_value
	return ""
