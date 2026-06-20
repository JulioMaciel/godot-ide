extends "res://tests/framework/test_case.gd"
## Covers StringNameConstExpander — recognizes a value-less `const NAME : StringName` declaration
## and builds the convention literal `<class>_<name>` (snake_cased).


func test_match_declaration() -> void:
	assert_eq(StringNameConstExpander.match_declaration("const FOO : StringName"), "FOO")
	assert_eq(StringNameConstExpander.match_declaration("\tconst BAR: StringName"), "BAR")
	# Has a value -> not a value-less declaration.
	assert_eq(StringNameConstExpander.match_declaration("const FOO: StringName = &\"x\""), "")
	assert_eq(StringNameConstExpander.match_declaration("var x := 1"), "")


func test_value_literal_snake_cases_both_parts() -> void:
	assert_eq(StringNameConstExpander.value_literal("BodyPart", "LEFT_ARM"), "body_part_left_arm")
