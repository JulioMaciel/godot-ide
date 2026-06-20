extends "res://tests/framework/test_case.gd"
## Covers VariantTypeNames.of — maps a Variant.Type (+ class hint for objects) to a type name
## string, "" for Nil/unknown.


func test_primitive_types() -> void:
	assert_eq(VariantTypeNames.of(TYPE_INT, ""), "int")
	assert_eq(VariantTypeNames.of(TYPE_FLOAT, ""), "float")
	assert_eq(VariantTypeNames.of(TYPE_BOOL, ""), "bool")
	assert_eq(VariantTypeNames.of(TYPE_STRING, ""), "String")
	assert_eq(VariantTypeNames.of(TYPE_VECTOR2, ""), "Vector2")


func test_object_uses_class_hint() -> void:
	assert_eq(VariantTypeNames.of(TYPE_OBJECT, "Node2D"), "Node2D")


func test_nil_and_unknown_are_empty() -> void:
	assert_eq(VariantTypeNames.of(TYPE_NIL, ""), "")
