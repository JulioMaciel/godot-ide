class_name TabContextMenu
extends PopupMenu
## Right-click menu for a tab: pin/unpin, the close-group actions, plus the per-file icon + tab-label
## controls. Presentation only — the shell supplies the clicked path + its state and performs the action.

## Close/pin/icon actions, plus one per tab-label mode (the LABEL_* ids map 1:1 to TabLabelFormatter.Mode
## via `mode_for`). Icon actions open the picker / clear the icon; the LABEL_* actions set the label mode.
enum Action {
	PIN, CLOSE, CLOSE_OTHERS, CLOSE_RIGHT, CLOSE_ALL,
	SET_ICON, REMOVE_ICON,
	LABEL_NAME, LABEL_ICON, LABEL_BOTH, LABEL_ICON_SHORT,
}

signal action_chosen(action: Action, path: String)

var _path: String = ""
var _label_submenu: PopupMenu

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)
	_label_submenu = PopupMenu.new()
	_label_submenu.id_pressed.connect(_on_id_pressed)  # submenu ids are LABEL_* actions too
	add_child(_label_submenu)

func show_for(path: String, pinned: bool, screen_pos: Vector2i, has_icon: bool, label_mode: int) -> void:
	_path = path
	clear()
	add_item("Unpin" if pinned else "Pin", Action.PIN)
	add_separator()
	add_item("Set Icon…", Action.SET_ICON)
	if has_icon:
		add_item("Remove Icon", Action.REMOVE_ICON)
	_build_label_submenu(label_mode)
	add_submenu_node_item("Tab Label", _label_submenu)
	add_separator()
	add_item("Close", Action.CLOSE)
	add_item("Close Others", Action.CLOSE_OTHERS)
	add_item("Close to the Right", Action.CLOSE_RIGHT)
	add_item("Close All", Action.CLOSE_ALL)
	reset_size()
	position = screen_pos
	popup()

## (Re)builds the "Tab Label" submenu as radio items, with the file's current mode checked.
func _build_label_submenu(label_mode: int) -> void:
	_label_submenu.clear()
	var entries: Array[Array] = [
		["Name Only", Action.LABEL_NAME, TabLabelFormatter.Mode.NAME],
		["Icon Only", Action.LABEL_ICON, TabLabelFormatter.Mode.ICON],
		["Icon + Name", Action.LABEL_BOTH, TabLabelFormatter.Mode.BOTH],
		["Icon + Short Name", Action.LABEL_ICON_SHORT, TabLabelFormatter.Mode.ICON_SHORT],
	]
	for entry in entries:
		_label_submenu.add_radio_check_item(entry[0], entry[1])
		var idx := _label_submenu.get_item_index(entry[1])
		_label_submenu.set_item_checked(idx, entry[2] == label_mode)

## The TabLabelFormatter.Mode a LABEL_* action selects (-1 for non-label actions).
static func mode_for(action: Action) -> int:
	match action:
		Action.LABEL_NAME: return TabLabelFormatter.Mode.NAME
		Action.LABEL_ICON: return TabLabelFormatter.Mode.ICON
		Action.LABEL_BOTH: return TabLabelFormatter.Mode.BOTH
		Action.LABEL_ICON_SHORT: return TabLabelFormatter.Mode.ICON_SHORT
		_: return -1

func _on_id_pressed(id: int) -> void:
	action_chosen.emit(id as Action, _path)
