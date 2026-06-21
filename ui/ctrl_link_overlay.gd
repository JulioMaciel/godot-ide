class_name CtrlLinkOverlay
extends Control
## Overlay that underlines the identifier under the mouse while Ctrl is held and it resolves to a
## definition target (Ctrl-click then jumps, like F12). The owning CodeEditorView does the mouse/Ctrl
## tracking and drives this via set_link / clear; this owns the drawing only (SRP). Input-ignoring, so
## it never steals events from the editor underneath.

var _view: CodeEdit
var _line := -1
var _start := -1
var _end := -1

func attach(view: CodeEdit) -> void:
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.caret_changed.connect(queue_redraw)
	view.text_changed.connect(queue_redraw)
	view.resized.connect(queue_redraw)
	var vscroll := view.get_v_scroll_bar()
	if vscroll != null:
		vscroll.value_changed.connect(func(_v: float) -> void: queue_redraw())
	var hscroll := view.get_h_scroll_bar()
	if hscroll != null:
		hscroll.value_changed.connect(func(_v: float) -> void: queue_redraw())

## Underlines columns [start, end) on `line`. No-op (just a redraw) when unchanged.
func set_link(line: int, start: int, end: int) -> void:
	if line == _line and start == _start and end == _end:
		return
	_line = line
	_start = start
	_end = end
	queue_redraw()

func clear() -> void:
	if _line == -1:
		return
	_line = -1
	_start = -1
	_end = -1
	queue_redraw()

func _draw() -> void:
	if _view == null or _line < 0:
		return
	var rect_start := _view.get_rect_at_line_column(_line, _start)
	var rect_end := _view.get_rect_at_line_column(_line, _end)
	if rect_start.position.x < 0 or rect_start.position.y < 0 or rect_end.position.x < 0:
		return  # the span is scrolled out of view
	var y := float(rect_start.position.y) + _view.get_line_height() - 2.0
	draw_line(Vector2(float(rect_start.position.x), y), Vector2(float(rect_end.position.x), y),
		ThemeProvider.TYPE, 1.0)
