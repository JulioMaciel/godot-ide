class_name TabStrip
extends TabBar
## Tab bar kept in sync with the DocumentStore. Owns only tab presentation;
## emits intents and lets the store decide what is open / active.

signal tab_activated(path: String)
signal tab_close_requested(path: String)
signal tab_context_requested(path: String, screen_pos: Vector2)
signal drop_forwarded(global_pos: Vector2, path: String)

var _paths: Array[String] = []
var _pinned: Dictionary[String, bool] = {}  # pinned paths (kept out of bulk-close, marked 📌)
# path → class colour resolver (set by the shell). TabBar can't tint a tab's title text, so a file's
# class colour is shown as a small square swatch icon instead; a transparent result means "no swatch".
var _color_resolver := Callable()

## Drag payload key (a tab being dragged carries its document path); see _get_drag_data.
const DRAG_TAB_KEY := &"tab_path"
const _SWATCH_SIZE := 10
# Cache of swatch textures by colour (shared across strips) so we don't rebuild a tiny image per tab.
static var _swatch_cache: Dictionary[Color, ImageTexture] = {}

func _ready() -> void:
	tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_NEVER  # middle-click closes (see _gui_input)
	tab_alignment = TabBar.ALIGNMENT_LEFT
	# Custom drag (a tab → another editor group / a split edge) replaces native within-bar rearrange.
	drag_to_rearrange_enabled = false
	clip_tabs = false
	tab_selected.connect(_on_tab_selected)
	tab_close_pressed.connect(_on_tab_close_pressed)

## A dragged tab carries its document path; the receiving editor group resolves the source + moves it.
func _get_drag_data(at_position: Vector2) -> Variant:
	var idx := get_tab_idx_at_point(at_position)
	if idx == -1 or idx >= _paths.size():
		return null
	var preview := Label.new()
	preview.text = get_tab_title(idx)
	set_drag_preview(preview)
	return {DRAG_TAB_KEY: _paths[idx]}

## Drop target for a tab dragged from elsewhere onto this strip — always treated as "move into
## this group" (never a split), regardless of where on the strip it lands. The owning EditorGroup
## resolves the rest (see `EditorGroup._on_tab_strip_drop`).
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has(DRAG_TAB_KEY)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	drop_forwarded.emit(get_global_transform() * at_position, data[DRAG_TAB_KEY])

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var mb := event as InputEventMouseButton
	var idx := get_tab_idx_at_point(mb.position)
	if idx == -1 or idx >= _paths.size():
		return
	match mb.button_index:
		MOUSE_BUTTON_MIDDLE:
			tab_close_requested.emit(_paths[idx])
			accept_event()
		MOUSE_BUTTON_RIGHT:
			tab_context_requested.emit(_paths[idx], get_global_transform() * mb.position)
			accept_event()

## Supplies a `path -> Color` callback (transparent = no class). The strip shows each file's class
## colour as a leading swatch icon, matching the editor's class highlighting + the file panel.
func set_color_resolver(resolver: Callable) -> void:
	_color_resolver = resolver

func add_document(doc: EditorDocument) -> void:
	_paths.append(doc.path)
	add_tab(_title_for(doc))
	var idx := _paths.size() - 1
	_apply_color_icon(idx, doc.path)
	current_tab = idx

## Re-applies every tab's class-colour swatch (after the project class index or a class colour changed).
func refresh_icons() -> void:
	for i in _paths.size():
		_apply_color_icon(i, _paths[i])

## Sets (or clears) tab `idx`'s swatch from the resolved class colour. Files declaring no class_name
## get no icon — TabBar can't tint the title text, so the swatch is the colour cue.
func _apply_color_icon(idx: int, path: String) -> void:
	if not _color_resolver.is_valid():
		return
	var color: Color = _color_resolver.call(path)
	if color.a <= 0.0:
		set_tab_icon(idx, null)
		return
	set_tab_icon(idx, _swatch(color))
	set_tab_icon_max_width(idx, _SWATCH_SIZE)

static func _swatch(color: Color) -> ImageTexture:
	if _swatch_cache.has(color):
		return _swatch_cache[color]
	var image := Image.create(_SWATCH_SIZE, _SWATCH_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var texture := ImageTexture.create_from_image(image)
	_swatch_cache[color] = texture
	return texture

func remove_document(path: String) -> void:
	var idx := _paths.find(path)
	if idx == -1:
		return
	_paths.remove_at(idx)
	_pinned.erase(path)
	remove_tab(idx)

# --- Pinning + ordering queries (driven by the tab context menu) -------------

func is_pinned(path: String) -> bool:
	return _pinned.has(path)

## Pins/unpins a tab: tracks state and re-titles it with a 📌 marker (the doc supplies the label).
func set_pinned(doc: EditorDocument, pinned: bool) -> void:
	if pinned:
		_pinned[doc.path] = true
	else:
		_pinned.erase(doc.path)
	var idx := _paths.find(doc.path)
	if idx != -1:
		set_tab_title(idx, _title_for(doc))

## Open paths in tab order (a snapshot — safe to close while iterating).
func ordered_paths() -> Array[String]:
	return _paths.duplicate()

## Paths sitting to the right of `path` in tab order.
func paths_to_right(path: String) -> Array[String]:
	var idx := _paths.find(path)
	if idx == -1:
		return []
	return _paths.slice(idx + 1)

func set_active(path: String) -> void:
	var idx := _paths.find(path)
	if idx != -1 and idx != current_tab:
		current_tab = idx

func update_modified(doc: EditorDocument) -> void:
	var idx := _paths.find(doc.path)
	if idx != -1:
		set_tab_title(idx, _title_for(doc))

func _title_for(doc: EditorDocument) -> String:
	var label := doc.display_name()
	if _pinned.has(doc.path):
		label = "📌 " + label
	if doc.is_modified:
		return "• " + label
	return label

func _on_tab_selected(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_activated.emit(_paths[idx])

func _on_tab_close_pressed(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_close_requested.emit(_paths[idx])
