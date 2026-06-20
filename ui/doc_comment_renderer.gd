class_name DocCommentRenderer
extends Control
## Overlay drawn on top of one CodeEditorView. For each visible `##` documentation line the caret
## is NOT on, it repaints the line with the Godot BBCode tags concealed and the inner text styled
## (a live preview, like Obsidian). The focused line keeps its raw markup — CodeEdit draws it
## underneath, untouched. SRP: this owns rendering only; it reads the editor's buffer/geometry and
## never mutates the document. Gated by `editor/doc_comment_preview`.

var _view: CodeEdit
# Faux bold/italic font variations over the editor font, cached by a 0..3 (bold|italic<<1) key.
var _font_cache: Dictionary[int, FontVariation] = {}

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

func _on_text_changed() -> void:
	# CodeEdit reflows after this signal; redraw next frame so geometry is settled.
	queue_redraw.call_deferred()

func _on_scrolled(_value: float) -> void:
	queue_redraw()

func _draw() -> void:
	if _view == null or not _enabled():
		return
	var caret_line := _view.get_caret_line()
	var first := _view.get_first_visible_line()
	var last := _view.get_last_full_visible_line()
	var line_count := _view.get_line_count()
	var base_font := _view.get_theme_font(&"font")
	var font_size := _view.get_theme_font_size(&"font_size")
	if base_font == null:
		return
	var line_h := _view.get_line_height()
	var bg := ThemeProvider.PANEL
	var doc_color := SyntaxColors.doc_comment_color()
	var code_color := ThemeProvider.STRING_NAME
	var code_bg := ThemeProvider.SURFACE
	for line in range(first, last + 1):
		if line == caret_line or line < 0 or line >= line_count:
			continue  # the focused line shows raw markup; out-of-range lines are stale
		var raw := _view.get_line(line)
		var indent := DocCommentMarkup._leading_ws_len(raw)
		var segments := DocCommentMarkup.parse(raw)
		if segments.is_empty():
			continue  # not a doc line, or no tags to conceal — leave it to CodeEdit
		var rect := _view.get_rect_at_line_column(line, indent)
		if rect.position.x < 0 or rect.position.y < 0:
			continue  # column not currently on screen
		var x := float(rect.position.x)
		var top := float(rect.position.y)
		# Cover the raw text (tags and all) with the code surface, then paint the rendered run.
		draw_rect(Rect2(x, top, size.x - x, line_h), bg)
		var baseline := top + (line_h - base_font.get_height(font_size)) * 0.5 + base_font.get_ascent(font_size)
		for seg in segments:
			x = _draw_segment(seg, x, top, baseline, line_h, font_size, doc_color, code_color, code_bg)

## Draws one styled segment starting at `x`, returning the x where the next segment begins.
func _draw_segment(seg: DocCommentSegment, x: float, top: float, baseline: float, line_h: float, font_size: int, doc_color: Color, code_color: Color, code_bg: Color) -> float:
	var font := _font_for(seg.bold, seg.italic)
	var width := font.get_string_size(seg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var color := doc_color
	if seg.has_color:
		color = seg.color
	elif seg.code:
		color = code_color
	if seg.code:
		draw_rect(Rect2(x, top + 1.0, width, line_h - 2.0), code_bg)
	draw_string(font, Vector2(x, baseline), seg.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	if seg.underline:
		draw_line(Vector2(x, baseline + 1.0), Vector2(x + width, baseline + 1.0), color)
	return x + width

## The editor font, or a cached faux-bold/italic variation of it (embolden + skew).
func _font_for(bold: bool, italic: bool) -> Font:
	var base := _view.get_theme_font(&"font")
	if not bold and not italic:
		return base
	var key := (1 if bold else 0) | (2 if italic else 0)
	if _font_cache.has(key):
		return _font_cache[key]
	var fv := FontVariation.new()
	fv.base_font = base
	if bold:
		fv.variation_embolden = 0.5
	if italic:
		fv.set_transform(Transform2D(0.0, Vector2.ONE, deg_to_rad(12.0), Vector2.ZERO))
	_font_cache[key] = fv
	return fv

func _enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DOC_COMMENT_PREVIEW, true)
