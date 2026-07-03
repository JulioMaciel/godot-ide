class_name EditorGroup
extends VBoxContainer
## One editor group: its own DocumentStore, TabStrip, and editor-host (views shown one at a time).
## A leaf of the split layout. The shell coordinates it through these owned components + the store/tab
## signals (kept identical to the former single-group wiring). MP1 keeps the components public so the
## coordinator drives them unchanged; later phases move per-group logic inward.

## Where a tab was dropped on this group (a quarter edge splits; the centre just moves the doc in).
enum Edge { CENTER, LEFT, RIGHT, TOP, BOTTOM }

signal tab_dropped(group: EditorGroup, path: String, edge: Edge)

var store: DocumentStore
var tab_strip: TabStrip
var editor_host: Control
var views: Dictionary[String, CodeEditorView] = {}
var active_view: CodeEditorView = null
# Read-only documentation tabs (godot-doc://Class) — hosted alongside `views` but a different control
# type (RichTextLabel page), so tracked separately. `active_view` is null while one of these is shown.
var doc_views: Dictionary[String, DocPageView] = {}
var active_doc_view: DocPageView = null
# The single Settings tab (godot-settings://Settings) — interactive PanelContainer, tracked
# separately for the same reason as doc_views (a different control type than a code view).
var settings_views: Dictionary[String, SettingsView] = {}
var active_settings_view: SettingsView = null
var preview_path: String = ""  # the single reusable "preview" tab in this group, or ""

func _init() -> void:
	store = DocumentStore.new()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 0)
	tab_strip = TabStrip.new()
	tab_strip.drop_forwarded.connect(_on_tab_strip_drop)
	add_child(tab_strip)
	editor_host = Control.new()
	editor_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# IGNORE so a drop over an empty host (no active view yet) bubbles straight to this group's
	# own _can_drop_data below, instead of being swallowed here.
	editor_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(editor_host)

# --- Drop target for a dragged tab (move into / split this group) -----------
#
# A real drag's drop search stops climbing at the first descendant with mouse_filter STOP — which
# is every CodeEdit/TabBar by default — so it normally never reaches this Control. CodeEditorView
# and TabStrip therefore implement their own _can_drop_data/_drop_data and forward here instead
# (`accept_drop` / `_on_tab_strip_drop`); this group's own overrides only fire for the rare direct
# hit (an empty editor_host, bubbled via MOUSE_FILTER_IGNORE above).

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has(TabStrip.DRAG_TAB_KEY)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	var path: String = data[TabStrip.DRAG_TAB_KEY]
	tab_dropped.emit(self, path, _edge_at(at_position))

## Forwarded from a CodeEditorView's own _drop_data (the common case — its CodeEdit fills the
## editor area and would otherwise swallow the drop). `global_pos` is mapped into this group's
## local space so the same edge-quarter rule applies regardless of which descendant was hit.
func accept_drop(global_pos: Vector2, path: String) -> void:
	var local: Vector2 = get_global_transform().affine_inverse() * global_pos
	tab_dropped.emit(self, path, _edge_at(local))

## Forwarded from the tab strip's own _drop_data — dropping onto a tab row always means "add as a
## tab here", never a split (regardless of which quarter of the group rect the strip occupies).
func _on_tab_strip_drop(_global_pos: Vector2, path: String) -> void:
	tab_dropped.emit(self, path, Edge.CENTER)

## Which quarter of the group a drop landed in (outer 25% bands = edges; the middle = centre).
func _edge_at(at_position: Vector2) -> Edge:
	if size.x > 0.0 and at_position.x < size.x * 0.25:
		return Edge.LEFT
	if size.x > 0.0 and at_position.x > size.x * 0.75:
		return Edge.RIGHT
	if size.y > 0.0 and at_position.y < size.y * 0.25:
		return Edge.TOP
	if size.y > 0.0 and at_position.y > size.y * 0.75:
		return Edge.BOTTOM
	return Edge.CENTER

## True if this group currently shows `path` (a code view, a documentation tab, or the settings tab).
func has(path: String) -> bool:
	return views.has(path) or doc_views.has(path) or settings_views.has(path)

## Whether the group has no open documents (drives split collapse).
func is_empty() -> bool:
	return views.is_empty() and doc_views.is_empty() and settings_views.is_empty()
