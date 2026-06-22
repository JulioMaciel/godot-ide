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


func test_expand_indented_still_produces_global_holder() -> void:
	# Folder-based model: every strenum is a standalone class_name file, so even an indented sugar line
	# expands to the global holder body (no inner-class form anymore).
	var out := StringEnumExpander.expand("\tstrenum Quality: rare, epic")
	assert_contains(out, "class_name Quality")
	assert_contains(out, "const rare: StringName = &\"quality_rare\"")
	assert_false("class Quality:" in out)


func test_enum_name_of() -> void:
	assert_eq(StringEnumExpander.enum_name_of("strenum Direction: north, south"), "Direction")
	assert_eq(StringEnumExpander.enum_name_of("var x = 1"), "")


func test_file_name_for_snake_cases() -> void:
	assert_eq(StringEnumExpander.file_name_for("Direction"), "direction.gd")
	assert_eq(StringEnumExpander.file_name_for("ItemQuality"), "item_quality.gd")


func test_expand_non_declaration_returns_empty() -> void:
	assert_eq(StringEnumExpander.expand("var x = 1"), "")
