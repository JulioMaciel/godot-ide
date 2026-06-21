class_name ReturnTypeMenu
extends PopupMenu
## Right-click picker for a function's return type. Offers ONLY type entries (no nav / colour /
## convert items) — the shell shows it instead of the normal menu when the click lands on a
## `func … -> Type:` return type. The shell passes a render tree: a leaf {label, color, action} →
## a coloured-swatch item; a group {group, items:[leaf…]} → a hover-expand submenu. PopupMenu can't
## tint item text per-row, so each type's editor syntax colour is shown as a leading swatch icon
## (see ColorSwatch). Presentation/dispatch only.

var _actions: Array[Callable] = []
var _submenus: Array[PopupMenu] = []
var _seq := 0  # ever-increasing → unique submenu node names (no collision with not-yet-freed olds)

func _ready() -> void:
	id_pressed.connect(_on_id_pressed)

## Populates and shows the picker at a screen position. Leaf and group items all index into one
## `_actions` array (id == index), so a pick from any submenu dispatches the same way.
func show_tree(entries: Array, screen_pos: Vector2i) -> void:
	clear()
	_free_submenus()
	_actions = []
	for entry: Dictionary in entries:
		if entry.has("group"):
			_add_group(entry)
		else:
			_add_leaf(self, entry)
	reset_size()
	position = screen_pos
	popup()

func _add_leaf(menu: PopupMenu, leaf: Dictionary) -> void:
	var color: Color = leaf.color
	var action: Callable = leaf.action
	var id := _actions.size()
	_actions.append(action)
	menu.add_icon_item(ColorSwatch.texture(color), str(leaf.label), id)

func _add_group(entry: Dictionary) -> void:
	var sub := PopupMenu.new()
	_seq += 1
	sub.name = "rtsub_%d" % _seq
	var items: Array = entry.items
	for leaf: Dictionary in items:
		_add_leaf(sub, leaf)
	sub.id_pressed.connect(_on_id_pressed)
	add_child(sub)
	_submenus.append(sub)
	add_submenu_item(str(entry.group), sub.name)

func _free_submenus() -> void:
	for sub in _submenus:
		if is_instance_valid(sub):
			sub.queue_free()
	_submenus.clear()

func _on_id_pressed(id: int) -> void:
	if id >= 0 and id < _actions.size() and _actions[id].is_valid():
		_actions[id].call()
