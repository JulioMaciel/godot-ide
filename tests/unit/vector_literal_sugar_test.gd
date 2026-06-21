extends "res://tests/framework/test_case.gd"
## Covers VectorLiteralSugar.classify — a `v<a>,<b>[,...]` value token → {type, value}. Verifies
## dimension-by-comma-count and float detection, plus the conservative {} bail-outs.


func test_two_ints_classify_vector2i() -> void:
	var r := VectorLiteralSugar.classify("v2,4")
	assert_eq(r["type"], "Vector2i")
	assert_eq(r["value"], "Vector2i(2,4)")


func test_float_value_classify_vector2() -> void:
	var r := VectorLiteralSugar.classify("v2.0,4")
	assert_eq(r["type"], "Vector2")
	assert_eq(r["value"], "Vector2(2.0,4)")


func test_three_components_classify_vector3i() -> void:
	assert_eq(VectorLiteralSugar.classify("v1,2,3")["value"], "Vector3i(1,2,3)")


func test_three_components_float_classify_vector3() -> void:
	assert_eq(VectorLiteralSugar.classify("v1,2,3.5")["value"], "Vector3(1,2,3.5)")


func test_four_components_classify_vector4i() -> void:
	assert_eq(VectorLiteralSugar.classify("v1,2,3,4")["value"], "Vector4i(1,2,3,4)")


func test_negative_values_supported() -> void:
	assert_eq(VectorLiteralSugar.classify("v-2,4")["value"], "Vector2i(-2,4)")


func test_one_component_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.classify("v2"))


func test_five_components_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.classify("v1,2,3,4,5"))


func test_non_numeric_value_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.classify("v2,a"))


func test_non_v_token_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.classify("2,4"))


func test_identifier_value_returns_empty() -> void:
	assert_empty(VectorLiteralSugar.classify("velocity"))
