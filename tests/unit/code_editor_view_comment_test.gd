extends "res://tests/framework/node_test_case.gd"
## Covers CodeEditorView.toggle_comment against a real CodeEdit buffer: single focused line and a
## multi-line block selection (the gutter/shortcut both funnel through this method).

var _view: CodeEditorView

func before_test() -> void:
	super.before_test()
	_view = CodeEditorView.new()
	_mount(_view)
	_view.bind_document(EditorDocument.new("res://t.gd", "var a := 1\nvar b := 2\nvar c := 3\n"), CodeHighlighter.new(), 4)

func test_single_line_comments_then_uncomments() -> void:
	_view.set_caret_line(0)
	_view.set_caret_column(0)
	_view.toggle_comment()
	assert_eq(_view.get_line(0), "# var a := 1")
	_view.toggle_comment()
	assert_eq(_view.get_line(0), "var a := 1")

func test_block_selection_comments_all_selected_lines() -> void:
	_view.select(0, 0, 2, 0)  # lines 0..1 (a col-0 tail on line 2 excludes line 2)
	_view.toggle_comment()
	assert_eq(_view.get_line(0), "# var a := 1")
	assert_eq(_view.get_line(1), "# var b := 2")
	assert_eq(_view.get_line(2), "var c := 3")  # outside the selection — untouched

func test_block_uncomments_when_every_line_already_commented() -> void:
	_view.set_caret_line(0)
	_view.toggle_comment()  # comment line 0
	_view.set_caret_line(1)
	_view.toggle_comment()  # comment line 1
	_view.select(0, 0, 1, 5)
	_view.toggle_comment()  # whole block already commented → uncomment
	assert_eq(_view.get_line(0), "var a := 1")
	assert_eq(_view.get_line(1), "var b := 2")
