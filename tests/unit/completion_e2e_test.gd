extends "res://tests/framework/node_test_case.gd"
## e2e for the completion pipeline: a real CodeEditorView -> completion_requested ->
## CompletionController -> CompletionEngine -> CompletionItemMapper -> the live CodeEdit popup.
## Reading get_code_completion_options() here also covers CompletionItemMapper through a real
## (active-popup) trigger, which a bare apply()+update() can't produce.


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func _options(view: CodeEditorView) -> Dictionary:
	var by_display: Dictionary = {}
	for opt in view.get_code_completion_options():
		by_display[opt["display_text"]] = opt
	return by_display


func test_global_completion_offers_local_symbol_with_kind() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("func helper():\n\tpass\nhe")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))

	view.set_caret_line(2)
	view.set_caret_column(2)  # after "he"
	view.request_code_completion(true)  # synchronous; runs the whole pipeline

	var opts := _options(view)
	assert_has(opts.keys(), "helper")
	assert_eq(opts["helper"]["kind"], CodeEdit.KIND_FUNCTION)


func test_type_position_offers_builtin_type() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("var x: Vec")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))

	view.set_caret_line(0)
	view.set_caret_column(10)  # after "var x: Vec"
	view.request_code_completion(true)

	assert_has(_options(view).keys(), "Vector2")
