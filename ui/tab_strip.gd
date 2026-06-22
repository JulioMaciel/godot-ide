class_name TabStrip
extends TabBar
## Tab bar kept in sync with the DocumentStore. Owns only tab presentation;
## emits intents and lets the store decide what is open / active.

signal tab_activated(path: String)
signal tab_close_requested(path: String)
signal tab_context_requested(path: String, screen_pos: Vector2)
signal drop_forwarded(global_pos: Vector2, path: String)
## The tab order changed via in-strip drag reorder (reorderable strips only); carries the new order.
signal tabs_reordered(ordered: Array[String])

var _paths: Array[String] = []
var _pinned: Dictionary[String, bool] = {}  # pinned paths (kept out of bulk-close, marked 📌)
# Reorderable mode (the strenum panel): an in-strip drag reorders tabs instead of the custom
# cross-group move. We do the reorder ourselves (a self-contained drag payload), so it works headless.
var _reorderable: bool = false
# path → class colour resolver (set by the shell). TabBar can't tint a tab's title text, so a file's
# class colour is shown as a small square swatch icon instead; a transparent result means "no swatch".
var _color_resolver := Callable()

## Drag payload key (a tab being dragged carries its document path); see _get_drag_data.
const DRAG_TAB_KEY := &"tab_path"
## Reorder drag payload key (a reorderable strip drags a tab's source index for an in-strip move).
const DRAG_REORDER_KEY := &"tab_reorder_from"
const _SWATCH_SIZE := 10
## Tab titles render larger than the editor body so the emoji icon (part of the title text) reads
## clearly — a fixed bump above the editor default (15), enlarging the whole label (emoji + name).
const TAB_FONT_SIZE := 20

func _ready() -> void:
	add_theme_font_size_override(&"font_size", TAB_FONT_SIZE)
	tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_NEVER  # middle-click closes (see _gui_input)
	tab_alignment = TabBar.ALIGNMENT_LEFT
	# Custom drag (a tab → another editor group / a split edge, OR an in-strip reorder) replaces native
	# within-bar rearrange entirely — we resolve the drop ourselves (works headless), so keep it off.
	drag_to_rearrange_enabled = false
	clip_tabs = false
	tab_selected.connect(_on_tab_selected)
	tab_close_pressed.connect(_on_tab_close_pressed)

## A dragged tab carries its document path (cross-group move); a reorderable strip instead carries the
## dragged tab's source index for an in-strip reorder, resolved in `_drop_data`.
func _get_drag_data(at_position: Vector2) -> Variant:
	var idx := get_tab_idx_at_point(at_position)
	if idx == -1 or idx >= _paths.size():
		return null
	var preview := Label.new()
	preview.text = get_tab_title(idx)
	set_drag_preview(preview)
	if _reorderable:
		return {DRAG_REORDER_KEY: idx}
	return {DRAG_TAB_KEY: _paths[idx]}

## Drop target. A normal strip accepts a cross-group tab (move into this group); a reorderable strip
## accepts only its own in-strip reorder payload.
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if _reorderable:
		return data is Dictionary and data.has(DRAG_REORDER_KEY)
	return data is Dictionary and data.has(DRAG_TAB_KEY)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	if _reorderable and data is Dictionary and data.has(DRAG_REORDER_KEY):
		var to_index := get_tab_idx_at_point(at_position)
		if to_index == -1:
			to_index = _paths.size() - 1  # dropped past the last tab → move to the end
		apply_reorder(int(data[DRAG_REORDER_KEY]), to_index)
		return
	drop_forwarded.emit(get_global_transform() * at_position, data[DRAG_TAB_KEY])

# --- In-strip reorder (the strenum panel) -----------------------------------

## Enables in-strip drag reorder (the strenum panel uses this; main editor strips drag across groups
## instead). Idempotent — just flips the mode; the drag handlers above branch on it.
func set_reorderable(enabled: bool) -> void:
	_reorderable = enabled

## Reorder: moves the tab + its `_paths` entry from `from_index` to `to_index`, keeping them aligned,
## then emits the new order. Drives both the in-strip drag drop and tests (called directly).
func apply_reorder(from_index: int, to_index: int) -> void:
	if from_index < 0 or from_index >= _paths.size():
		return
	to_index = clampi(to_index, 0, _paths.size() - 1)
	if from_index == to_index:
		return
	move_tab(from_index, to_index)
	_sync_path_move(from_index, to_index)

## Moves the `_paths` entry from `from_index` to `to_index` (no TabBar mutation — the caller handles
## that) and emits the new order. No-op for an out-of-range source.
func _sync_path_move(from_index: int, to_index: int) -> void:
	if from_index < 0 or from_index >= _paths.size():
		return
	to_index = clampi(to_index, 0, _paths.size() - 1)
	if from_index == to_index:
		return
	var path := _paths[from_index]
	_paths.remove_at(from_index)
	_paths.insert(to_index, path)
	tabs_reordered.emit(ordered_paths())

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
	return ColorSwatch.texture(color, _SWATCH_SIZE)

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
	refresh_title(doc)

## Re-applies a tab's title from `_title_for` (after its icon, label mode, pin, or modified state
## changed). No-op if the doc isn't in this strip.
func refresh_title(doc: EditorDocument) -> void:
	var idx := _paths.find(doc.path)
	if idx != -1:
		set_tab_title(idx, _title_for(doc))

## Composes the tab title from the file's per-file emoji icon + label mode (read statically from the
## stores, as ProjectFileTree reads FolderColorStore) plus pin/modified state. TabLabelFormatter owns
## the actual string layout.
func _title_for(doc: EditorDocument) -> String:
	return TabLabelFormatter.compose(
		doc.display_name(),
		FileIconStore.icon_of(doc.path),
		TabLabelModeStore.mode_of(doc.path),
		_pinned.has(doc.path),
		doc.is_modified,
	)

func _on_tab_selected(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_activated.emit(_paths[idx])

func _on_tab_close_pressed(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_close_requested.emit(_paths[idx])
