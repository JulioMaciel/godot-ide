extends "res://tests/framework/test_case.gd"
## Covers VectorLiteralSugar.rewrite — the `var x = v2,4 ` declaration sugar. The trailing space
## is the trigger (included in the input). Verifies dimension-by-comma-count, float detection,
## type-hint insertion, and the conservative bail-out ({}) for anything unrecognised.


func test_two_ints_becomes_vector2i() -> void:
	var r := VectorLiteralSugar.rewrite("var some_name = v2,4 ")
	assert_eq(r["line"], "var some_name: Vector2i = Vector2i(2,4)")
	assert_eq(r["caret"], r["line"].length())


func test_float_value_becomes_vector2() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v2.0,4 ")
	assert_eq(r["line"], "var p: Vector2 = Vector2(2.0,4)")


func test_three_components_becomes_vector3i() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v1,2,3 ")
	assert_eq(r["line"], "var p: Vector3i = Vector3i(1,2,3)")


func test_three_components_float_becomes_vector3() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v1,2,3.5 ")
	assert_eq(r["line"], "var p: Vector3 = Vector3(1,2,3.5)")


func test_four_components_becomes_vector4i() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v1,2,3,4 ")
	assert_eq(r["line"], "var p: Vector4i = Vector4i(1,2,3,4)")


func test_const_declaration_supported() -> void:
	var r := VectorLiteralSugar.rewrite("const C = v2,4 ")
	assert_eq(r["line"], "const C: Vector2i = Vector2i(2,4)")


func test_indentation_preserved() -> void:
	var r := VectorLiteralSugar.rewrite("\t\tvar p = v2,4 ")
	assert_eq(r["line"], "\t\tvar p: Vector2i = Vector2i(2,4)")


func test_negative_values_supported() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v-2,4 ")
	assert_eq(r["line"], "var p: Vector2i = Vector2i(-2,4)")


func test_existing_hint_kept_not_duplicated() -> void:
	var r := VectorLiteralSugar.rewrite("var p: Vector2 = v2,4 ")
	assert_eq(r["line"], "var p: Vector2 = Vector2(2,4)")


func test_inner_spaces_around_values_normalised() -> void:
	var r := VectorLiteralSugar.rewrite("var p = v2, 4 ")
	assert_eq(r["line"], "var p: Vector2i = Vector2i(2,4)")


func test_non_declaration_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("x = v2,4 "))


func test_one_component_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("var p = v2 "))


func test_five_components_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("var p = v1,2,3,4,5 "))


func test_non_numeric_value_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("var p = v2,a "))


func test_identifier_value_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("var p = velocity "))


func test_without_trailing_space_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.rewrite("var p = v2,4"))
