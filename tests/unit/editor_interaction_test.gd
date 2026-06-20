extends "res://tests/framework/node_test_case.gd"
## Interaction: the as-you-type fixes vs autocomplete. A *structural* typing fix (e.g. new-line
## keyword sugar) must SUPPRESS the completion request for that keystroke; a plain word char that
## triggers no fix must REQUEST completion. (Both run from the deferred _on_text_changed.)

var _completion_requested := false


func before_test() -> void:
	super.before_test()
	_completion_requested = false


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	view.completion_requested.connect(func(_d: EditorDocument, _l: int, _c: int) -> void: _completion_requested = true)
	return view


func test_structural_typing_fix_suppresses_completion() -> void:
	var view := _make_view("")
	view.set_caret_line(0)
	view.set_caret_column(0)
	view.insert_text_at_caret("v")   # -> new-line sugar (structural)
	await _await_frames(2)
	assert_eq(view.get_line(0), "var ")        # the fix fired
	assert_false(_completion_requested)        # ...and completion was NOT requested


func test_plain_word_char_requests_completion() -> void:
	var view := _make_view("")
	view.set_caret_line(0)
	view.set_caret_column(0)
	view.insert_text_at_caret("a")   # no fix matches "a"
	await _await_frames(2)
	assert_eq(view.get_line(0), "a")           # no rewrite
	assert_true(_completion_requested)         # as-you-type completion was requested
