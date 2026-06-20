extends "res://tests/framework/test_case.gd"
## Covers StringEnumExpander — recognizes the `strenum Name: a, b` sugar and expands it into a
## global `class_name` holder of prefixed StringName constants plus the `all` array.


func test_is_declaration() -> void:
	assert_true(StringEnumExpander.is_declaration("strenum Direction: north, south"))
	assert_false(StringEnumExpander.is_declaration("var x = 1"))


func test_expand_produces_holder_class() -> void:
	var out := StringEnumExpander.expand("strenum Direction: north, south")
	assert_contains(out, "class_name Direction")
	assert_contains(out, "const north: StringName = &\"direction_north\"")
	assert_contains(out, "const south: StringName = &\"direction_south\"")
	assert_contains(out, "const all: Array[StringName] = [north, south]")


func test_expand_non_declaration_returns_empty() -> void:
	assert_eq(StringEnumExpander.expand("var x = 1"), "")
