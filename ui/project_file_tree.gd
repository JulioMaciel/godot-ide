class_name ProjectFileTree
extends Tree
## File dock: shows the opened project folder, filtered to GDScript files.
## Translates mouse buttons into open intents; knows nothing about tabs.

## How a file should be opened (the shell decides the tab behaviour).
## SPLIT = open in a second editor group beside the active one (middle-click).
enum Mode { PREVIEW, NEW_TAB, FOCUS_OR_OPEN, SPLIT }

signal file_requested(path: String, mode: int)
signal file_context_requested(path: String, screen_pos: Vector2)
signal file_move_requested(src_path: String, target_dir: String)
signal autosize_requested(width: float)  # mid-click the scrollbar → fit the panel to its content

const SCRIPT_EXT := "gd"
const _DRAG_FILE_KEY := &"file_path"  # key carried in the drag payload Dictionary
# "Rainbow tabulation": each nesting level gets its own colour so hierarchy reads at a glance.
const _DEPTH_COLORS: Array[Color] = [
	ThemeProvider.TYPE, ThemeProvider.STRING, ThemeProvider.ACCENT,
	ThemeProvider.MEMBER, ThemeProvider.KEYWORD, ThemeProvider.NUMBER,
]

var _root_dir: String = ""
var _show_hidden: bool = false
# path → class colour resolver (set by the shell). A file declaring a class_name is tinted to its
# class colour (matching the editor + tab swatches); a transparent result falls back to the depth colour.
var _class_color_resolver := Callable()

func _ready() -> void:
	hide_root = true
	allow_rmb_select = true
	add_theme_constant_override(&"v_separation", 3)
	item_activated.connect(_on_item_activated)
	var vscroll := _find_v_scroll()
	if vscroll != null:
		vscroll.gui_input.connect(_on_vscroll_input)

## The Tree's vertical scrollbar is an internal child (no public getter), so find it by type.
func _find_v_scroll() -> VScrollBar:
	for child in get_children(true):
		if child is VScrollBar:
			return child as VScrollBar
	return null

# --- Autosize the panel to its content (mid-click the vertical scrollbar) ----

func _on_vscroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE:
		autosize_requested.emit(_content_width())

## Width needed to show the widest *visible* row (collapsed groups' children are excluded), including
## its indentation. Used to fit the file panel to its content.
func _content_width() -> float:
	var root := get_root()
	if root == null:
		return 0.0
	var font := get_theme_font(&"font")
	var font_size := get_theme_font_size(&"font_size")
	var indent := maxi(get_theme_constant(&"item_margin"), 16)
	var widest := 0.0
	var stack: Array[Array] = []  # [item, depth]
	var child := root.get_first_child()
	while child != null:
		stack.append([child, 0])
		child = child.get_next()
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var item: TreeItem = entry[0]
		var depth: int = entry[1]
		var text_width := font.get_string_size(item.get_text(0), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		widest = maxf(widest, depth * indent + text_width + 48.0)  # fold arrow + icon + padding
		if not item.is_collapsed():
			var sub := item.get_first_child()
			while sub != null:
				stack.append([sub, depth + 1])
				sub = sub.get_next()
	return widest

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	var item := get_item_at_position(mb.position)
	if item == null:
		return
	var path := _path_of(item)
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		var target := path if not path.is_empty() else _dir_path_of(item)
		file_context_requested.emit(target, get_global_transform() * mb.position)
		accept_event()
		return
	if path.is_empty():
		return  # a folder/root row — let the Tree expand/collapse it
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			if not mb.double_click:  # double-click is handled by item_activated (NEW_TAB)
				file_requested.emit(path, Mode.PREVIEW)
		MOUSE_BUTTON_MIDDLE:
			file_requested.emit(path, Mode.SPLIT)  # open in a second group beside the active one
			accept_event()

## Supplies a `path -> Color` callback (transparent = no class). File rows that declare a class_name
## tint to its class colour instead of the depth "rainbow" colour.
func set_class_color_resolver(resolver: Callable) -> void:
	_class_color_resolver = resolver

func set_root(dir: String) -> void:
	_root_dir = dir
	_rebuild()

func refresh() -> void:
	_rebuild()

## Re-applies row colours to the existing tree without a disk rebuild — preserves expand/scroll/
## selection state. Use after a class colour or a file's class_name changed; structural changes
## (add/remove/rename files) still go through refresh().
func recolor() -> void:
	var root := get_root()
	if root != null:
		_recolor_children(root, 0)

## Re-applies file-leaf labels (the per-file emoji icon prefix) in place — preserves expand/scroll/
## selection state. Use after a file's icon changed; structural changes still go through refresh().
func relabel() -> void:
	var root := get_root()
	if root != null:
		_relabel_children(root)

func _relabel_children(parent: TreeItem) -> void:
	var child := parent.get_first_child()
	while child != null:
		var path := _path_of(child)
		if path.is_empty():  # folder row — recurse
			_relabel_children(child)
		else:
			child.set_text(0, _leaf_text(path, path.get_file().get_basename()))
		child = child.get_next()

## A file leaf's label: its emoji icon (when set) followed by the base name. The file tree always shows
## icon + full name (it isn't space-constrained like the tabs, which honour a per-file label mode).
func _leaf_text(path: String, basename: String) -> String:
	var icon := FileIconStore.icon_of(path)
	return icon + " " + basename if not icon.is_empty() else basename

func _recolor_children(parent: TreeItem, depth: int) -> void:
	var color := _DEPTH_COLORS[depth % _DEPTH_COLORS.size()]
	var hidden_paths := HiddenPathsStore.hidden_paths()
	var child := parent.get_first_child()
	while child != null:
		var path := _path_of(child)
		if path.is_empty():  # folder row — keep its depth colour (or override), recurse into it
			var dir_path := _dir_path_of(child)
			var is_hidden := hidden_paths.has(dir_path)
			child.set_custom_color(0, _dir_color(dir_path, color, is_hidden))
			_recolor_children(child, depth + 1)
		else:  # file leaf — re-resolve its class colour
			child.set_custom_color(0, _leaf_color(path, color, hidden_paths.has(path)))
		child = child.get_next()

func root_dir() -> String:
	return _root_dir

## The colour currently shown for a folder row (a user override or the depth "rainbow" fallback) —
## used to pre-seed the colour picker so it opens on what the user actually sees, not a fixed default.
func current_color_of(dir_path: String) -> Color:
	var item := _find_dir_item(get_root(), dir_path)
	return item.get_custom_color(0) if item != null else Color.WHITE

func _find_dir_item(parent: TreeItem, dir_path: String) -> TreeItem:
	if parent == null:
		return null
	var child := parent.get_first_child()
	while child != null:
		if _path_of(child).is_empty():  # folder row
			if _dir_path_of(child) == dir_path:
				return child
			var found := _find_dir_item(child, dir_path)
			if found != null:
				return found
		child = child.get_next()
	return null

## When true, user-hidden paths still render (dimmed) instead of being filtered out.
func set_show_hidden(value: bool) -> void:
	if _show_hidden == value:
		return
	_show_hidden = value
	_rebuild()

func show_hidden() -> bool:
	return _show_hidden

# --- Drag & drop (move a file into a folder) --------------------------------

func _get_drag_data(at_position: Vector2) -> Variant:
	var item := get_item_at_position(at_position)
	if item == null:
		return null
	var path := _path_of(item)
	if path.is_empty():
		return null  # only files (with a metadata path) are draggable
	var preview := Label.new()
	preview.text = path.get_file()
	set_drag_preview(preview)
	return {_DRAG_FILE_KEY: path}

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has(_DRAG_FILE_KEY) and get_item_at_position(at_position) != null

func _drop_data(at_position: Vector2, data: Variant) -> void:
	var item := get_item_at_position(at_position)
	if item == null:
		return
	var src: String = data[_DRAG_FILE_KEY]
	var target_dir := _drop_dir(item)
	if not target_dir.is_empty() and target_dir != src.get_base_dir():
		file_move_requested.emit(src, target_dir)

## The destination directory for a drop on `item`: a file's parent dir, or a folder's own path.
func _drop_dir(item: TreeItem) -> String:
	var path := _path_of(item)
	if not path.is_empty():
		return path.get_base_dir()
	return _dir_path_of(item)

## Rebuilds a folder's absolute path from its ancestor texts (folders carry no metadata; their
## texts are the real names — only file leaves strip `.gd`, so this is exact for folder rows).
func _dir_path_of(item: TreeItem) -> String:
	var parts := PackedStringArray()
	var node := item
	var root := get_root()
	while node != null and node != root:
		parts.insert(0, node.get_text(0))
		node = node.get_parent()
	if parts.is_empty():
		return _root_dir
	return _root_dir.path_join("/".join(parts))

func _rebuild() -> void:
	clear()
	if _root_dir.is_empty():
		return
	var root := create_item()
	root.set_text(0, _root_dir.get_file())
	_populate(root, _root_dir, 0)

func _populate(parent: TreeItem, dir_path: String, depth: int) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	var color := _DEPTH_COLORS[depth % _DEPTH_COLORS.size()]
	var hidden_paths := HiddenPathsStore.hidden_paths()
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			var is_hidden := hidden_paths.has(full)
			if not is_hidden or _show_hidden:
				if dir.current_is_dir():
					var branch := create_item(parent)
					branch.set_text(0, entry)
					branch.set_selectable(0, false)
					branch.set_custom_color(0, _dir_color(full, color, is_hidden))
					_populate(branch, full, depth + 1)
				elif entry.get_extension() == SCRIPT_EXT:
					var leaf := create_item(parent)
					leaf.set_text(0, _leaf_text(full, entry.get_basename()))  # hide the redundant `.gd`
					leaf.set_metadata(0, full)
					leaf.set_custom_color(0, _leaf_color(full, color, is_hidden))
		entry = dir.get_next()
	dir.list_dir_end()

## A file row's colour: its class colour when the file declares a class_name, else the depth "rainbow"
## colour. Dimmed (alpha 0.4) when the path is user-hidden, matching the folder rows.
func _leaf_color(path: String, depth_color: Color, is_hidden: bool) -> Color:
	var base := depth_color
	if _class_color_resolver.is_valid():
		var class_color: Color = _class_color_resolver.call(path)
		if class_color.a > 0.0:
			base = class_color
	return Color(base.r, base.g, base.b, 0.4) if is_hidden else base

## A folder row's colour: the user override when one is set for `dir_path`, else the depth "rainbow"
## colour. Dimmed (alpha 0.4) when the path is user-hidden, matching the file rows.
func _dir_color(dir_path: String, depth_color: Color, is_hidden: bool) -> Color:
	var base := FolderColorStore.color_of(dir_path) if FolderColorStore.has_color(dir_path) else depth_color
	return Color(base.r, base.g, base.b, 0.4) if is_hidden else base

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
