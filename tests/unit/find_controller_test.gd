extends "res://tests/framework/node_test_case.gd"
## e2e for FindController — coordinates a real FindBar with a real CodeEditorView: searching
## selects the nearest match, next/prev navigate (and wrap), replace-all rewrites the buffer,
## and the bar shows the match count.


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func _wire(content: String) -> Array:
	var view := _make_view(content)
	var bar: FindBar = _mount(FindBar.new())
	var controller: FindController = _mount(FindController.new())
	controller.setup(bar, func() -> CodeEditorView: return view)
	return [view, bar, controller]


func test_search_selects_first_match() -> void:
	var w := _wire("foo\nfoo bar\nfoo")
	var view: CodeEditorView = w[0]
	var bar: FindBar = w[1]
	bar.open("foo")  # emits search_changed -> _on_search positions the nearest match
	assert_eq(view.get_caret_line(), 0)


func test_find_next_navigates_and_wraps() -> void:
	var w := _wire("foo\nfoo bar\nfoo")
	var view: CodeEditorView = w[0]
	var bar: FindBar = w[1]
	bar.open("foo")
	bar.find_next.emit()
	assert_eq(view.get_caret_line(), 1)
	bar.find_next.emit()
	assert_eq(view.get_caret_line(), 2)
	bar.find_next.emit()  # wraps back to the first
	assert_eq(view.get_caret_line(), 0)


func test_find_prev_wraps_backward() -> void:
	var w := _wire("foo\nfoo\nfoo")
	var view: CodeEditorView = w[0]
	var bar: FindBar = w[1]
	bar.open("foo")          # index 0
	bar.find_prev.emit()     # wraps to the last match
	assert_eq(view.get_caret_line(), 2)


func test_replace_all_rewrites_buffer() -> void:
	var w := _wire("foo\nfoo bar\nfoo")
	var view: CodeEditorView = w[0]
	var bar: FindBar = w[1]
	bar.open("foo")
	bar._replace.text = "X"
	bar.replace_all.emit()
	assert_eq(view.text, "X\nX bar\nX")


func test_bar_shows_match_count() -> void:
	var w := _wire("foo\nfoo\nfoo")
	var bar: FindBar = w[1]
	bar.open("foo")
	assert_eq(bar._match_label.text, "1 / 3")
