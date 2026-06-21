extends "res://tests/framework/node_test_case.gd"
## e2e for the as-you-type fixes in CodeEditorView. They run from `_on_text_changed`, which fires
## on the DEFERRED text_changed signal — so we insert the trigger char, await a frame, then assert
## the rewritten line. The line is pre-seeded with set_document_text (which suppresses the signal)
## so only the final keystroke drives the fix. Settings isolated -> default toggles (sugar on).


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


## Seeds the line/caret, types `trigger`, and waits for the deferred fix to apply.
func _seed_and_type(view: CodeEditorView, seed: String, caret_col: int, trigger: String) -> void:
	view.set_document_text(seed, 0, caret_col)
	view.insert_text_at_caret(trigger)
	await _await_frames(2)


func test_new_line_sugar_expands_keyword() -> void:
	var view := _make_view("")
	await _seed_and_type(view, "", 0, "v")  # type "v" on an empty line
	assert_eq(view.get_line(0), "var ")


func test_vector_abbrev_in_value_position() -> void:
	var view := _make_view("x = v2")
	await _seed_and_type(view, "x = v2", 6, " ")  # space after "v2"
	assert_eq(view.get_line(0), "x = Vector2 ")


func test_space_after_func_name_adds_parens() -> void:
	var view := _make_view("func foo")
	await _seed_and_type(view, "func foo", 8, " ")
	assert_eq(view.get_line(0), "func foo()")


func test_dash_after_signature_expands_return_arrow() -> void:
	var view := _make_view("func foo()")
	await _seed_and_type(view, "func foo()", 10, "-")
	assert_eq(view.get_line(0), "func foo() -> ")


func test_double_zero_after_assign_becomes_float() -> void:
	var view := _make_view("x = 0")
	await _seed_and_type(view, "x = 0", 5, "0")
	assert_eq(view.get_line(0), "x = 0.")


func test_bracket_after_dictionary_decl_becomes_brace() -> void:
	var view := _make_view("var d: Dictionary = ")
	await _seed_and_type(view, "var d: Dictionary = ", 20, "[")
	assert_eq(view.get_line(0), "var d: Dictionary = {")


func test_var_value_int_decl_becomes_typed() -> void:
	var view := _make_view("var number 9")
	await _seed_and_type(view, "var number 9", 12, " ")  # space after "9"
	assert_eq(view.get_line(0), "var number: int = 9")


func test_var_value_stringname_decl() -> void:
	var view := _make_view("var text tx")
	await _seed_and_type(view, "var text tx", 11, " ")
	assert_eq(view.get_line(0), "var text: StringName = &\"tx\"")


func test_var_value_bool_decl() -> void:
	var view := _make_view("var flag t")
	await _seed_and_type(view, "var flag t", 10, " ")
	assert_eq(view.get_line(0), "var flag: bool = true")


func test_var_value_vector_decl_no_equals() -> void:
	var view := _make_view("var p v2,4")
	await _seed_and_type(view, "var p v2,4", 10, " ")
	assert_eq(view.get_line(0), "var p: Vector2i = Vector2i(2,4)")


func test_var_value_enter_expands_and_adds_line() -> void:
	var view := _make_view("var number 9")
	view.set_document_text("var number 9", 0, 12)  # caret at end of the shorthand
	assert_true(view._try_expand_var_value())
	assert_eq(view.get_line(0), "var number: int = 9")
	assert_eq(view.get_line_count(), 2)  # Enter dropped to a fresh line
