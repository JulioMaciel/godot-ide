class_name ReturnTypeListDialog
extends PopupWindow
## Editor for the return-type picker layout (ReturnTypeLayout): reorder entries and gather types into
## named groups (which render as submenus in the picker). A Tree mirrors the layout; toolbar buttons
## run a pure ReturnTypeLayout op on the selected row, persist via ReturnTypeLayoutStore, and rebuild.
## Self-contained — it edits only static type tokens / category placeholders + group structure; the
## live dynamic types (project classes, file enums, strenums) are expanded later by the picker itself.

const _COL := 0
const _ICON_W := 14
const _NEW_GROUP_ID := 1_000_000

var _tree: ReturnTypeTree
var _layout: Array = []
var _add_menu: PopupMenu
var _group_menu: PopupMenu
var _add_choices: PackedStringArray = PackedStringArray()
var _group_indices: PackedInt32Array = PackedInt32Array()

func _ready() -> void:
	title = "Customize return-type list"
	min_size = Vector2i(420, 460)
	# NOT wrap_controls: a Window wraps to its content's *minimum* size, and the Tree + flow toolbar
	# stretch that past the screen, pushing the toolbar/footer off-screen. Keep an explicit size and
	# let the Tree scroll internally (see CLAUDE.md "wrap_controls" gotcha).
	wrap_controls = false
	visible = false
	close_requested.connect(hide)

	var background := ColorRect.new()
	background.color = ThemeProvider.SURFACE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	margin.add_child(box)

	var hint := Label.new()
	hint.text = "Drag rows to reorder, or drop onto a type/group to gather them together — or use the toolbar."
	hint.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)

	box.add_child(_build_toolbar())

	_tree = ReturnTypeTree.new()
	_tree.hide_root = true
	_tree.columns = 1
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.select_mode = Tree.SELECT_MULTI
	_tree.drop_mode_flags = Tree.DROP_MODE_ON_ITEM | Tree.DROP_MODE_INBETWEEN
	_tree.item_edited.connect(_on_item_edited)  # inline group rename
	_tree.rows_dropped.connect(_on_rows_dropped)
	box.add_child(_tree)

	box.add_child(_build_footer())

## Loads the saved layout and shows the editor at a fixed size clamped to the app window.
func open() -> void:
	_layout = ReturnTypeLayoutStore.current()
	_rebuild()
	var bound := get_tree().root.size
	popup_centered(Vector2i(mini(460, bound.x - 60), mini(580, bound.y - 60)))

# --- Construction -----------------------------------------------------------

func _build_toolbar() -> Control:
	var bar := HFlowContainer.new()
	bar.add_child(_btn("Up", _move.bind(-1)))
	bar.add_child(_btn("Down", _move.bind(1)))
	bar.add_child(_btn("New group", _on_new_group))
	bar.add_child(_build_group_menu_button())
	bar.add_child(_btn("Move out", _on_move_out))
	bar.add_child(_build_add_menu_button())
	bar.add_child(_btn("Remove", _on_remove))
	return bar

func _build_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.add_child(_btn("Reset to default", _on_reset))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(_btn("Close", hide))
	return row

func _build_add_menu_button() -> MenuButton:
	var mb := MenuButton.new()
	mb.text = "Add type"
	_add_menu = mb.get_popup()
	_add_menu.id_pressed.connect(_on_add_id)
	mb.about_to_popup.connect(_populate_add_menu)
	return mb

func _build_group_menu_button() -> MenuButton:
	var mb := MenuButton.new()
	mb.text = "Move into group"
	_group_menu = mb.get_popup()
	_group_menu.id_pressed.connect(_on_group_id)
	mb.about_to_popup.connect(_populate_group_menu)
	return mb

func _btn(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b

# --- Tree (re)build ---------------------------------------------------------

func _rebuild(select_path: Array = []) -> void:
	_tree.clear()
	var root := _tree.create_item()
	for i in _layout.size():
		var entry: Variant = _layout[i]
		if entry is String:
			_decorate_leaf(_tree.create_item(root), entry, [i])
		elif entry is Dictionary:
			var gitem := _tree.create_item(root)
			gitem.set_text(_COL, ReturnTypeLayout.group_name(entry))
			gitem.set_custom_color(_COL, ThemeProvider.ACCENT)
			gitem.set_editable(_COL, true)  # double-click / Rename → inline edit
			gitem.set_metadata(_COL, [i])
			var items := ReturnTypeLayout.group_items(entry)
			var labels := PackedStringArray()
			for j in items.size():
				_decorate_leaf(_tree.create_item(gitem), items[j], [i, j])
				labels.append(ReturnTypeLayout.display_label(items[j]))
			# Visible even collapsed — answers "what's in this group" without expanding it.
			gitem.set_tooltip_text(_COL,
				", ".join(labels) if not labels.is_empty() else "(empty — drag a type here)")
	if not select_path.is_empty():
		_select_path(root, select_path)

func _decorate_leaf(item: TreeItem, token: String, path: Array) -> void:
	item.set_text(_COL, ReturnTypeLayout.display_label(token))
	item.set_icon(_COL, ColorSwatch.texture(_token_color(token)))
	item.set_icon_max_width(_COL, _ICON_W)
	item.set_metadata(_COL, path)

## The editor swatch colour for a token, mirroring the picker (category colour for placeholders).
func _token_color(token: String) -> Color:
	match token:
		ReturnTypeLayout.PH_ENUMS: return SyntaxColors.enum_color("")
		ReturnTypeLayout.PH_CLASSES: return SyntaxColors.user_class_color("")
		ReturnTypeLayout.PH_STRENUMS: return SyntaxColors.strenum_color("")
		_: return SyntaxColors.type_color(token)

func _select_path(parent: TreeItem, path: Array) -> bool:
	var child := parent.get_first_child()
	while child != null:
		if child.get_metadata(_COL) == path:
			child.select(_COL)
			return true
		if _select_path(child, path):
			return true
		child = child.get_next()
	return false

# --- Selection helpers ------------------------------------------------------

func _selected_path() -> Array:
	var item := _tree.get_selected()
	if item == null:
		return []
	var meta: Variant = item.get_metadata(_COL)
	return meta if meta is Array else []

# --- Edit handlers ----------------------------------------------------------

func _apply(new_layout: Array, select_path: Array = []) -> void:
	_layout = new_layout
	ReturnTypeLayoutStore.save(_layout)
	_rebuild(select_path)

func _move(dir: int) -> void:
	var path := _selected_path()
	if path.is_empty():
		return
	var moved := path.duplicate()
	moved[moved.size() - 1] += dir
	_apply(ReturnTypeLayout.move(_layout, path, dir), moved)

func _on_new_group() -> void:
	_apply(ReturnTypeLayout.new_group(_layout, "Group"))

func _on_move_out() -> void:
	var path := _selected_path()
	if path.size() == 2:
		_apply(ReturnTypeLayout.move_out(_layout, path[0], path[1]))

func _on_remove() -> void:
	var path := _selected_path()
	if not path.is_empty():
		_apply(ReturnTypeLayout.remove(_layout, path))

func _on_reset() -> void:
	ReturnTypeLayoutStore.reset()
	_layout = ReturnTypeLayoutStore.current()
	_rebuild()

## Drag-and-drop reorder/grouping: a dragged single group repositions among top-level entries; any
## other drag (one or more leaves) reorders or gathers via ReturnTypeLayout.move_leaves.
func _on_rows_dropped(from_paths: Array, to_path: Array, section: int) -> void:
	if from_paths.size() == 1 and from_paths[0].size() == 1 and _layout[from_paths[0][0]] is Dictionary:
		_apply(ReturnTypeLayout.move_group(_layout, from_paths[0][0], to_path, section))
	else:
		_apply(ReturnTypeLayout.move_leaves(_layout, from_paths, to_path, section))

func _on_item_edited() -> void:
	var item := _tree.get_edited()
	if item == null:
		return
	var path: Variant = item.get_metadata(_COL)
	if path is Array and path.size() == 1 and _layout[path[0]] is Dictionary:
		_apply(ReturnTypeLayout.rename_group(_layout, path[0], item.get_text(_COL)), path)

# --- Dropdown menus ---------------------------------------------------------

func _populate_add_menu() -> void:
	_add_menu.clear()
	_add_choices = ReturnTypeLayout.available_types(_layout)
	if _add_choices.is_empty():
		_add_menu.add_item("(all types already listed)", -1)
		_add_menu.set_item_disabled(0, true)
		return
	for k in _add_choices.size():
		_add_menu.add_item(ReturnTypeLayout.display_label(_add_choices[k]), k)

func _on_add_id(id: int) -> void:
	if id >= 0 and id < _add_choices.size():
		_apply(ReturnTypeLayout.add_type(_layout, _add_choices[id]))

func _populate_group_menu() -> void:
	_group_menu.clear()
	_group_indices = PackedInt32Array()
	for i in _layout.size():
		if _layout[i] is Dictionary:
			_group_menu.add_item(ReturnTypeLayout.group_name(_layout[i]), _group_indices.size())
			_group_indices.append(i)
	if not _group_indices.is_empty():
		_group_menu.add_separator()
	_group_menu.add_item("New group…", _NEW_GROUP_ID)

func _on_group_id(id: int) -> void:
	var path := _selected_path()
	if path.size() != 1 or not (_layout[path[0]] is String):
		return  # only a top-level type can be moved into a group
	if id == _NEW_GROUP_ID:
		var with_group := ReturnTypeLayout.new_group(_layout, "Group")
		_apply(ReturnTypeLayout.move_into_group(with_group, path[0], with_group.size() - 1))
	elif id >= 0 and id < _group_indices.size():
		_apply(ReturnTypeLayout.move_into_group(_layout, path[0], _group_indices[id]))
