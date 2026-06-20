extends "res://tests/framework/test_case.gd"
## Covers StringNameLiteralContext.is_stringname_position — whether a string literal being closed
## should widen to `&"…"` (the IDE treats string literals as StringName by default).

## `start` is the column of the opening quote of the literal being closed.

func test_untyped_declaration_widens() -> void:
	# `var x = "` -> opening quote at column 8.
	assert_true(StringNameLiteralContext.is_stringname_position("var x = \"hi\"", 0, 8))


func test_explicit_string_type_stays_plain() -> void:
	# `var x: String = "` -> opening quote at column 16.
	assert_false(StringNameLiteralContext.is_stringname_position("var x: String = \"hi\"", 0, 16))


func test_stringname_param_default_widens() -> void:
	var line := "func f(a: StringName = \"x\"):"
	assert_true(StringNameLiteralContext.is_stringname_position(line, 0, line.find("\"")))


func test_reassignment_to_stringname_var_widens() -> void:
	var text := "var s: StringName = &\"a\"\ns = \"b\""
	# Line 1 is `s = "b"`; opening quote at column 4.
	assert_true(StringNameLiteralContext.is_stringname_position(text, 1, 4))


func test_plain_call_argument_does_not_widen() -> void:
	assert_false(StringNameLiteralContext.is_stringname_position("print(\"hi\")", 0, 6))
