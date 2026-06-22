extends "res://tests/framework/test_case.gd"
## Covers DictKeyFill — the pure parser/scaffolding for intelligent enum-keyed Dictionary entry.


func test_parse_types_extracts_key_and_value() -> void:
	var t := DictKeyFill.parse_types("var resistances: Dictionary[GE.DMG, float] = {")
	assert_eq(t.get("key_type", ""), "GE.DMG")
	assert_eq(t.get("value_type", ""), "float")


func test_parse_types_tolerates_nested_value_generic() -> void:
	var t := DictKeyFill.parse_types("const m: Dictionary[Direction, Array[int]] = {")
	assert_eq(t.get("key_type", ""), "Direction")
	assert_eq(t.get("value_type", ""), "Array[int]")


func test_parse_types_returns_empty_for_non_dict() -> void:
	assert_true(DictKeyFill.parse_types("var x: int = 0").is_empty())
	assert_true(DictKeyFill.parse_types("var x = {}").is_empty())


func test_is_inside_literal_requires_assignment_brace() -> void:
	var line := "var r: Dictionary[GE.DMG, float] = {}"
	# Caret between the braces (column at the `{` + 1).
	var col := line.find("{") + 1
	assert_true(DictKeyFill.is_inside_literal(line, col))


func test_is_inside_literal_false_when_brace_not_assigned() -> void:
	assert_false(DictKeyFill.is_inside_literal("func foo() -> void: {", 21))


func test_is_inside_literal_false_when_caret_past_close_brace() -> void:
	var line := "var r: Dictionary[GE.DMG, float] = {}"
	assert_false(DictKeyFill.is_inside_literal(line, line.length()))  # caret after `}`


func test_key_prefix_appends_dot() -> void:
	assert_eq(DictKeyFill.key_prefix("GE.DMG"), "GE.DMG.")
	assert_eq(DictKeyFill.key_prefix("Direction"), "Direction.")


func test_key_prefix_empty_for_lowercase_type() -> void:
	assert_eq(DictKeyFill.key_prefix("float"), "")  # builtins aren't enum-like keys


func test_entry_line_uses_zero_default() -> void:
	assert_eq(DictKeyFill.entry_line("\t", "GE.DMG.fire", "float"), "\tGE.DMG.fire : 0.0,")
	assert_eq(DictKeyFill.entry_line("\t", "Direction.north", "StringName"), "\tDirection.north : &\"\",")


func test_fill_block_one_entry_per_key() -> void:
	var keys := PackedStringArray(["GE.DMG.fire", "GE.DMG.ice"])
	var block := DictKeyFill.fill_block("\t", keys, "int")
	assert_eq(block, "\tGE.DMG.fire : 0,\n\tGE.DMG.ice : 0,")


func test_fill_block_empty_for_no_keys() -> void:
	assert_eq(DictKeyFill.fill_block("\t", PackedStringArray(), "int"), "")
