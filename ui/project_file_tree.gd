class_name ProjectFileTree
extends Tree
## File dock: shows the opened project folder, filtered to GDScript files.
## Emits file_activated(path) on double-click / Enter; knows nothing about tabs.

signal file_activated(path: String)

const SCRIPT_EXT := "gd"

var _root_dir: String = ""

func _ready() -> void:
	hide_root = true
	allow_rmb_select = true
	item_activated.connect(_on_item_activated)

func set_root(dir: String) -> void:
	_root_dir = dir
	_rebuild()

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

func _on_item_activated() -> void:
	var selected := get_selected()
	if selected == null:
		return
	var meta_value: Variant = selected.get_metadata(0)
	if typeof(meta_value) == TYPE_STRING:
		var path: String = meta_value
		if not path.is_empty():
			file_activated.emit(path)
