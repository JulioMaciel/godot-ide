class_name EditorContextMenu
extends PopupMenu
## Right-click menu in the script editor. Built dynamically by the shell from the token under the
## cursor (nav + colour customisation + enum convert). Each entry carries a Callable the shell runs.
## A label of "-" inserts a separator. Presentation/dispatch only.

## Emitted for a bulk-colour pick; an empty id is the "reset all" sentinel.
signal bulk_chosen(category_id: StringName)

const _SUBMENU := "bulk_colours"
const _RESET_ALL := -2

var _actions: Array[Callable] = []
var _bulk: PopupMenu
var _bulk_ids: Array[StringName] = []

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)
	_build_bulk_submenu()

func show_actions(labels: Array[String], actions: Array[Callable], screen_pos: Vector2i) -> void:
	clear()
	_actions = actions
	for i in labels.size():
		if labels[i] == "-":
			add_separator()
		else:
			add_item(labels[i], i)  # id == index into _actions
	add_separator()
	add_submenu_item("Editor colours", _SUBMENU)
	reset_size()
	position = screen_pos
	popup()

func _on_id_pressed(id: int) -> void:
	if id >= 0 and id < _actions.size() and _actions[id].is_valid():
		_actions[id].call()

# --- Bulk colour categories (a fixed submenu) -------------------------------

func _build_bulk_submenu() -> void:
	_bulk = PopupMenu.new()
	_bulk.name = _SUBMENU
	var entries := [
		["All keywords", SyntaxColorStore.CAT_KEYWORD],
		["All members", SyntaxColorStore.CAT_MEMBER],
		["All numbers", SyntaxColorStore.CAT_NUMBER],
		["All methods", SyntaxColorStore.CAT_FUNCTION],
		["All user classes", SyntaxColorStore.CAT_USER_CLASS],
		["All numerics", SyntaxColorStore.CAT_NUMERIC],
		["All traits", SyntaxColorStore.CAT_TRAIT],
		["All string enums", SyntaxColorStore.CAT_STRENUM],
	]
	for i in entries.size():
		var entry: Array = entries[i]
		_bulk.add_item(entry[0], i)
		_bulk_ids.append(entry[1] as StringName)
	_bulk.add_separator()
	_bulk.add_item("Reset all custom colours", _RESET_ALL)
	_bulk.id_pressed.connect(_on_bulk_id)
	add_child(_bulk)

func _on_bulk_id(id: int) -> void:
	if id == _RESET_ALL:
		bulk_chosen.emit(&"")
	elif id >= 0 and id < _bulk_ids.size():
		bulk_chosen.emit(_bulk_ids[id])
