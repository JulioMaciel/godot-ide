extends "res://tests/framework/test_case.gd"
## Covers VarValueSugar.rewrite — the `=`-less typed var-value shorthand. The trailing space (the space
## trigger) is optional, so the same helper serves the Enter trigger. Verifies each value class and the
## conservative {} bail-outs (bare decl, `=`/`:` forms, unclassifiable token).


func test_integer_becomes_int() -> void:
	var r := VarValueSugar.rewrite("var number 9 ")
	assert_eq(r["line"], "var number: int = 9")
	assert_eq(r["caret"], r["line"].length())


func test_float_becomes_float() -> void:
	assert_eq(VarValueSugar.rewrite("var number 9.9 ")["line"], "var number: float = 9.9")


func test_t_becomes_bool_true() -> void:
	assert_eq(VarValueSugar.rewrite("var flag t ")["line"], "var flag: bool = true")


func test_f_becomes_bool_false() -> void:
	assert_eq(VarValueSugar.rewrite("var flag f ")["line"], "var flag: bool = false")


func test_true_keyword_becomes_bool_true() -> void:
	assert_eq(VarValueSugar.rewrite("var flag true ")["line"], "var flag: bool = true")


func test_false_keyword_becomes_bool_false() -> void:
	assert_eq(VarValueSugar.rewrite("var flag false ")["line"], "var flag: bool = false")


func test_short_word_becomes_stringname() -> void:
	assert_eq(VarValueSugar.rewrite("var text tx ")["line"], "var text: StringName = &\"tx\"")


func test_word_becomes_stringname_never_plain_string() -> void:
	assert_eq(VarValueSugar.rewrite("var text failed ")["line"], "var text: StringName = &\"failed\"")


func test_vector_token_becomes_typed_constructor() -> void:
	assert_eq(VarValueSugar.rewrite("var p v2,4 ")["line"], "var p: Vector2i = Vector2i(2,4)")


func test_vector_float_token_becomes_vector2() -> void:
	assert_eq(VarValueSugar.rewrite("var p v2.0,4 ")["line"], "var p: Vector2 = Vector2(2.0,4)")


func test_const_supported() -> void:
	assert_eq(VarValueSugar.rewrite("const C 9 ")["line"], "const C: int = 9")


func test_indentation_preserved() -> void:
	assert_eq(VarValueSugar.rewrite("\t\tvar x 9 ")["line"], "\t\tvar x: int = 9")


func test_negative_integer_supported() -> void:
	assert_eq(VarValueSugar.rewrite("var n -9 ")["line"], "var n: int = -9")


func test_works_without_trailing_space_for_enter_trigger() -> void:
	assert_eq(VarValueSugar.rewrite("var n 9")["line"], "var n: int = 9")


func test_bare_declaration_returns_empty() -> void:
	assert_empty(VarValueSugar.rewrite("var health "))


func test_equals_form_returns_empty() -> void:
	assert_empty(VarValueSugar.rewrite("var x = 9 "))


func test_typed_hint_form_returns_empty() -> void:
	assert_empty(VarValueSugar.rewrite("var x: int "))


func test_unclassifiable_token_returns_empty() -> void:
	assert_empty(VarValueSugar.rewrite("var x @# "))
