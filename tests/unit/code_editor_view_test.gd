extends "res://tests/framework/node_test_case.gd"
## e2e for CodeEditorView (a real CodeEdit mounted in the scene tree). Covers the synchronous
## buffer/document API and config; the as-you-type fixes fire on the DEFERRED text_changed
## (our runner has no await), so their pure logic is covered in the respective *_test suites.

var _edited := false


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())  # _ready connects signals
	var doc := EditorDocument.new("res://x.gd", content)
	var highlighter := GdScriptHighlighterFactory.create(content)
	view.bind_document(doc, highlighter, 4)
	return view


func test_bind_document_sets_text_and_registers_comment_delimiter() -> void:
	var view := _make_view("var x := 1")
	assert_eq(view.text, "var x := 1")
	assert_eq(view.document.text, "var x := 1")
	# Guards the documented gotcha: without the `#` comment delimiter CodeEdit mis-tracks
	# is_in_string and wraps completion options in quotes.
	assert_true(view.has_comment_delimiter("#"))


func test_set_document_text_syncs_document_caret_and_emits() -> void:
	var view := _make_view("old")
	view.text_edited.connect(func(_d: EditorDocument) -> void: _edited = true)
	view.set_document_text("new line\nsecond", 1, 3)
	assert_eq(view.text, "new line\nsecond")
	assert_eq(view.get_caret_line(), 1)
	assert_eq(view.get_caret_column(), 3)
	assert_eq(view.document.text, "new line\nsecond")
	assert_true(view.document.is_modified)
	assert_true(_edited)


func test_apply_quick_fix_replaces_one_line() -> void:
	var view := _make_view("var x = 1\nvar y = 2")
	view.apply_quick_fix(0, "var x := 1")
	assert_eq(view.get_line(0), "var x := 1")
	assert_eq(view.get_line(1), "var y = 2")
	assert_eq(view.document.text, "var x := 1\nvar y = 2")


func test_apply_diagnostics_and_lookup_by_line() -> void:
	var view := _make_view("var x := 1\nbad line\nok")
	var diags: Array[Diagnostic] = [Diagnostic.new(Diagnostic.Severity.ERROR, 1, "bad stuff")]
	view.apply_diagnostics(diags)
	assert_eq(view.diagnostic_at_line(1), "bad stuff")
	assert_eq(view.diagnostic_at_line(0), "")
	# Re-applying with an empty set clears prior marks.
	view.apply_diagnostics([] as Array[Diagnostic])
	assert_eq(view.diagnostic_at_line(1), "")


func test_open_double_quote_start() -> void:
	var view := _make_view("")
	assert_eq(view._open_double_quote_start("var s = \"hi", 10), 8)  # caret inside the string
	assert_eq(view._open_double_quote_start("var s = x", 9), -1)     # not in a string
	assert_eq(view._open_double_quote_start("# \"comment", 9), -1)   # inside a comment


func test_in_string_or_comment() -> void:
	var view := _make_view("")
	assert_true(view._in_string_or_comment("x = \"hi", 7))
	assert_false(view._in_string_or_comment("x = 1", 5))
	assert_true(view._in_string_or_comment("# comment", 9))


# Regression: the current-line highlight is drawn from caret position alone, regardless of
# focus, so a view left behind on tab/panel switch kept showing it as if still active.
func test_current_line_highlight_only_shows_while_focused() -> void:
	var view := _make_view("var x := 1")
	view.grab_focus()
	assert_true(view.highlight_current_line)
	view.release_focus()
	assert_false(view.highlight_current_line)
	view.grab_focus()
	assert_true(view.highlight_current_line)


# Regression: Control._make_custom_tooltip is called even when _get_tooltip returns "" (e.g.
# hovering a symbol with no doc/diagnostic) — returning a panel there popped up an empty box.
func test_make_custom_tooltip_returns_null_when_text_is_empty() -> void:
	var view := _make_view("var adjsahdjsh: String = \"x\"")
	assert_null(view._make_custom_tooltip(""))


func test_make_custom_tooltip_returns_panel_when_text_is_present() -> void:
	var view := _make_view("var x := 1")
	var tooltip: Object = view._make_custom_tooltip("hello")
	assert_not_null(tooltip)
	assert_true(tooltip is PanelContainer)
	(tooltip as Node).free()


# Ctrl-hover navigation: word_span finds the identifier span under the mouse column.
func test_word_span_covers_identifier_under_column() -> void:
	assert_eq(CodeEditorView.word_span("var count := 1", 6), Vector2i(4, 9))   # inside "count"
	assert_eq(CodeEditorView.word_span("var count := 1", 4), Vector2i(4, 9))   # at the start
	assert_eq(CodeEditorView.word_span("var count := 1", 9), Vector2i(4, 9))   # just past the end


func test_word_span_empty_off_a_word() -> void:
	assert_eq(CodeEditorView.word_span("a + b", 2), Vector2i(-1, -1))   # on the "+"
	assert_eq(CodeEditorView.word_span("a + b", 3), Vector2i(-1, -1))   # the space before "b"
	assert_eq(CodeEditorView.word_span("", 0), Vector2i(-1, -1))         # empty line


# The right edge of a word still resolves it (Ctrl-clicking just past a token navigates it).
func test_word_span_right_edge_resolves_preceding_word() -> void:
	assert_eq(CodeEditorView.word_span("a + b", 1), Vector2i(0, 1))     # the space after "a" -> "a"
