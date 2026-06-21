extends "res://tests/framework/test_case.gd"
## Covers ReturnDefaults.value_for — the seed `return` value for a return type. void → "" (sentinel);
## builtins → idiomatic literal or `Type()`; object/unknown types → null.


func test_void_is_empty_sentinel() -> void:
	assert_eq(ReturnDefaults.value_for("void"), "")


func test_scalar_literals() -> void:
	assert_eq(ReturnDefaults.value_for("int"), "0")
	assert_eq(ReturnDefaults.value_for("float"), "0.0")
	assert_eq(ReturnDefaults.value_for("bool"), "false")


func test_string_types() -> void:
	assert_eq(ReturnDefaults.value_for("String"), "\"\"")
	assert_eq(ReturnDefaults.value_for("StringName"), "&\"\"")
	assert_eq(ReturnDefaults.value_for("NodePath"), "^\"\"")


func test_containers() -> void:
	assert_eq(ReturnDefaults.value_for("Array"), "[]")
	assert_eq(ReturnDefaults.value_for("Dictionary"), "{}")


func test_constructor_builtins() -> void:
	assert_eq(ReturnDefaults.value_for("Vector2"), "Vector2()")
	assert_eq(ReturnDefaults.value_for("Vector3i"), "Vector3i()")
	assert_eq(ReturnDefaults.value_for("Color"), "Color()")
	assert_eq(ReturnDefaults.value_for("PackedStringArray"), "PackedStringArray()")


func test_object_and_unknown_types_default_null() -> void:
	assert_eq(ReturnDefaults.value_for("Node"), "null")        # engine class (not a Variant builtin)
	assert_eq(ReturnDefaults.value_for("Player"), "null")      # user class
	assert_eq(ReturnDefaults.value_for("Variant"), "null")
