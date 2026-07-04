extends "res://tests/framework/node_test_case.gd"
## e2e for the ordering of `CodeEditorView._apply_typing_fixes()` — the fixed, 12-step as-you-type
## sugar chain (new-line keyword sugar -> oneline-func -> func-parens -> return-arrow -> zero-float ->
## vector-abbrev -> var-value -> dict-bracket -> dict-value-separator -> quick-symbol -> logical-op-shift
## -> stringname-const -> unconditional double-space-collapse fallback). Each step is unit-tested in
## isolation elsewhere; these tests instead construct inputs where two adjacent candidates could
## plausibly both match, and pin which one the real chain picks by calling `_apply_typing_fixes()`
## directly (the real per-keystroke entry point for character-driven sugar).


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func test_bare_v_on_empty_line_expands_new_line_sugar_before_vector_abbrev_can_apply() -> void:
	var view := _make_view("v")
	view.set_caret_line(0)
	view.set_caret_column(1)
	assert_true(view._apply_typing_fixes())
	assert_eq(view.get_line(0), "var ")


func test_v2_after_assignment_expands_vector_abbrev_not_new_line_sugar() -> void:
	var view := _make_view("var pos = v2 ")
	view.set_caret_line(0)
	view.set_caret_column(view.get_line(0).length())
	assert_true(view._apply_typing_fixes())
	assert_eq(view.get_line(0), "var pos = Vector2 ")


func test_const_stringname_double_space_expands_literal_not_collapsed() -> void:
	var view := _make_view("class_name Foo\nconst K_NAME : StringName  ")
	view.set_caret_line(1)
	view.set_caret_column(view.get_line(1).length())
	assert_true(view._apply_typing_fixes())
	assert_eq(view.get_line(1), "const K_NAME : StringName = &\"foo_k_name\"")


func test_const_stringname_shape_without_class_name_falls_back_to_double_space_collapse() -> void:
	var view := _make_view("const K_NAME : StringName  ")
	view.set_caret_line(0)
	view.set_caret_column(view.get_line(0).length())
	assert_false(view._apply_typing_fixes())
	assert_eq(view.get_line(0), "const K_NAME : StringName ")


func test_plain_double_space_without_any_shape_collapses() -> void:
	var view := _make_view("var x = 1  ")
	view.set_caret_line(0)
	view.set_caret_column(view.get_line(0).length())
	assert_false(view._apply_typing_fixes())
	assert_eq(view.get_line(0), "var x = 1 ")
