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


func test_expand_indented_produces_inner_class() -> void:
	# An indented strenum becomes an inner `class` (the Enums.Quality.Rare form), not a global holder.
	var out := StringEnumExpander.expand("\tstrenum Quality: rare, epic")
	assert_contains(out, "\tclass Quality:")
	assert_contains(out, "\t\tconst rare: StringName = &\"quality_rare\"")
	assert_contains(out, "\t\tconst epic: StringName = &\"quality_epic\"")
	assert_contains(out, "\t\tconst all: Array[StringName] = [rare, epic]")
	assert_false("class_name" in out)


func test_expand_non_declaration_returns_empty() -> void:
	assert_eq(StringEnumExpander.expand("var x = 1"), "")
