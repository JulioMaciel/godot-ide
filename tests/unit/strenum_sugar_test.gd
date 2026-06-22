extends "res://tests/framework/node_test_case.gd"
## Covers the strenum sugar at the view layer: pressing Enter on a `strenum Name: a, b` line removes
## the sugar line from the buffer and emits `strenum_file_requested` (the shell then creates the file
## under strenum/). The signal flag is a member var (lambdas capture locals by value — see CLAUDE.md).

var _requested: String = ""


func before_test() -> void:
	super.before_test()
	_requested = ""


func test_enter_emits_request_and_removes_the_sugar_line() -> void:
	tree.root.size = Vector2i(800, 600)
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", "strenum Quality: rare, epic\n"), GdScriptHighlighterFactory.create(""), 4)
	view.strenum_file_requested.connect(func(line: String) -> void: _requested = line)
	view.set_caret_line(0)
	view.set_caret_column(view.get_line(0).length())
	assert_true(view._try_expand_strenum())
	assert_contains(_requested, "strenum Quality")
	assert_false(view.text.contains("strenum Quality"))  # the sugar line is gone (file created elsewhere)


func test_enter_ignores_non_strenum_line() -> void:
	tree.root.size = Vector2i(800, 600)
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", "var x := 1\n"), GdScriptHighlighterFactory.create(""), 4)
	view.set_caret_line(0)
	view.set_caret_column(view.get_line(0).length())
	assert_false(view._try_expand_strenum())
	assert_eq(_requested, "")
