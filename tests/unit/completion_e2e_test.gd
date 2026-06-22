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


func test_override_stub_offered_and_commits_indented() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("extends Node\n_re")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))

	view.set_caret_line(1)
	view.set_caret_column(3)  # after "_re", at the class body — a declaration context
	view.request_code_completion(true)

	# The override stub is offered with a multi-line insert_text routed through the live popup.
	var opts := _options(view)
	assert_has(opts.keys(), "_ready")
	assert_contains(String(opts["_ready"]["insert_text"]), "func _ready() -> void:")

	# Selecting it and committing replaces the partial with the full, base-indented stub.
	var options: Array = view.get_code_completion_options()
	for i in options.size():
		if options[i]["display_text"] == "_ready":
			view.set_code_completion_selected_index(i)
			break
	assert_true(view._try_commit_override())
	assert_eq(view.text, "extends Node\nfunc _ready() -> void:\n\tpass")


func test_postfix_stub_offered_and_commits_rewrite() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("velocity.if")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))

	view.set_caret_line(0)
	view.set_caret_column(11)  # after the fully-typed "velocity.if" — the realistic state
	view.request_code_completion(true)

	# The postfix option survives even when fully typed (the display marker keeps it from being hidden)
	# and carries a sentinel-marked insert_text.
	var disp := "if" + PostfixTemplate.DISPLAY_SUFFIX
	var opts := _options(view)
	assert_has(opts.keys(), disp)
	assert_eq(String(opts[disp]["insert_text"]), PostfixTemplate.SENTINEL + "if")

	# Selecting it rewrites the whole statement, not a plain word-replace.
	var options: Array = view.get_code_completion_options()
	for i in options.size():
		if options[i]["display_text"] == disp:
			view.set_code_completion_selected_index(i)
			break
	assert_true(view._try_commit_postfix())
	assert_eq(view.text, "if velocity:")


func test_type_position_offers_builtin_type() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("var x: Vec")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))

	view.set_caret_line(0)
	view.set_caret_column(10)  # after "var x: Vec"
	view.request_code_completion(true)

	assert_has(_options(view).keys(), "Vector2")
