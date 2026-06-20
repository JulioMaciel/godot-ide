class_name LineCommentGutter
extends Button
## Floating affordance pinned to the right edge of the focused line in a CodeEdit, just inside the
## vertical scrollbar. Clicking it comments/uncomments the focused line (or the selected block).
## Its single responsibility is the visual affordance + placement + glyph; the actual buffer edit
## is emitted upward via `toggle_requested` and performed by the owning CodeEditorView. The
## comment/uncomment direction is read through CommentToggle (shared with the edit, so glyph and
## action never disagree). Gated by `editor/line_comment_button`.

signal toggle_requested

var _view: CodeEdit
var _suppressed: bool = false  # forced off (e.g. a read-only documentation view)
const _RIGHT_MARGIN := 4.0
const _PAD := 6.0

func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE  # clicking it must not steal focus from the editor
	mouse_filter = Control.MOUSE_FILTER_STOP
	text = CommentToggle.HASH
	visible = false
	add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	pressed.connect(func() -> void: toggle_requested.emit())

## Binds to a CodeEdit: adds itself as a child overlay and tracks the signals that move the
## focused line on screen (caret, scroll, resize, text). Call once, after the view is in the tree.
func attach(view: CodeEdit) -> void:
	_view = view
	view.add_child(self)
	view.caret_changed.connect(refresh)
	view.text_changed.connect(refresh)
	view.resized.connect(refresh)
	var vscroll := view.get_v_scroll_bar()
	if vscroll != null:
		vscroll.value_changed.connect(_on_scrolled)
	refresh.call_deferred()

## Forces the affordance permanently off (a read-only documentation view never offers commenting).
func suppress() -> void:
	_suppressed = true
	visible = false

func _on_scrolled(_value: float) -> void:
	refresh()

## Repositions onto the focused line and refreshes the glyph/tooltip. Hides when the feature is
## off or the focused line is scrolled out of view.
func refresh() -> void:
	if _view == null or _suppressed or not _enabled():
		visible = false
		return
	if not _view.has_selection() and _view.get_line(_view.get_caret_line()).strip_edges().is_empty():
		visible = false
		return
	var rect := _view.get_rect_at_line_column(_view.get_caret_line(), 0)
	if rect.position.y < 0:  # the focused line is not currently visible
		visible = false
		return
	var line_h := _view.get_line_height()
	size = Vector2(line_h + _PAD, line_h)
	var vscroll := _view.get_v_scroll_bar()
	var inset: float = vscroll.size.x if vscroll != null and vscroll.visible else 0.0
	position = Vector2(_view.size.x - size.x - inset - _RIGHT_MARGIN, float(rect.position.y))
	visible = true
	_update_glyph()

## Tints the glyph + sets the tooltip to reflect the toggle direction for the current line/block
## (dim "#" = will comment; accent "#" = will uncomment).
func _update_glyph() -> void:
	var target := CommentToggle.selection_range(_view.has_selection(), _view.get_caret_line(),
		_view.get_selection_from_line(), _view.get_selection_to_line(), _view.get_selection_to_column())
	var lines := PackedStringArray()
	for i in range(target.x, target.y + 1):
		lines.append(_view.get_line(i))
	var count := target.y - target.x + 1
	if CommentToggle.should_comment(lines):
		add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
		tooltip_text = "Comment line" if count == 1 else "Comment %d lines" % count
	else:
		add_theme_color_override(&"font_color", ThemeProvider.ACCENT)
		tooltip_text = "Uncomment line" if count == 1 else "Uncomment %d lines" % count

func _enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.LINE_COMMENT_BUTTON, true)
