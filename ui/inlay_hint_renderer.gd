class_name InlayHintRenderer
extends Control
## Overlay drawn on top of one CodeEditorView. For each visible inferred declaration (`var x := expr`
## with no explicit `: Type`), it paints a faint `: Type` after the line's text — the non-invasive
## "inlay type hint" other IDEs show. SRP: this owns rendering only; it reads the editor's buffer/
## geometry and never mutates the document. The inferred type comes from a provider callable supplied
## by the shell (so the view/overlay hold no engine reference). Gated by `editor/inlay_type_hints`.

var _view: CodeEdit
# (full_text, line_text) -> inferred type String ("" = no hint). Bound to the engine by the shell.
var _provider := Callable()

## Binds to a CodeEdit: adds itself as a transparent, input-ignoring overlay and tracks the signals
## that move text on screen (caret/scroll/resize/edit). Call once, after the view is in the tree.
func attach(view: CodeEdit) -> void:
	_view = view
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # never intercept editor input
	view.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.caret_changed.connect(queue_redraw)
	view.text_changed.connect(_on_text_changed)
	view.resized.connect(queue_redraw)
	var vscroll := view.get_v_scroll_bar()
	if vscroll != null:
		vscroll.value_changed.connect(_on_scrolled)
	var hscroll := view.get_h_scroll_bar()
	if hscroll != null:
		hscroll.value_changed.connect(_on_scrolled)
	queue_redraw.call_deferred()

## The hint provider: `cb(full_text, line_text) -> String` (the inferred type, "" for none).
func set_provider(provider: Callable) -> void:
	_provider = provider
	queue_redraw()

func _on_text_changed() -> void:
	# CodeEdit reflows after this signal; redraw next frame so geometry is settled.
	queue_redraw.call_deferred()

func _on_scrolled(_value: float) -> void:
	queue_redraw()

func _draw() -> void:
	if _view == null or not _provider.is_valid() or not _enabled():
		return
	var font := _view.get_theme_font(&"font")
	if font == null:
		return
	var font_size := _view.get_theme_font_size(&"font_size")
	var line_h := _view.get_line_height()
	var color := ThemeProvider.FG_DIM
	var first := _view.get_first_visible_line()
	var last := _view.get_last_full_visible_line()
	var line_count := _view.get_line_count()
	var full_text := _view.text
	for line in range(first, last + 1):
		if line < 0 or line >= line_count:
			continue
		var line_text := _view.get_line(line)
		var type: String = _provider.call(full_text, line_text)
		if type.is_empty():
			continue
		# Anchor just after the last character of the line (the column past its end).
		var rect := _view.get_rect_at_line_column(line, line_text.length())
		if rect.position.x < 0 or rect.position.y < 0:
			continue  # the line end is scrolled out of view horizontally
		var top := float(rect.position.y)
		var baseline := top + (line_h - font.get_height(font_size)) * 0.5 + font.get_ascent(font_size)
		draw_string(font, Vector2(float(rect.position.x) + 6.0, baseline), ": " + type,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.INLAY_TYPE_HINTS, true)
