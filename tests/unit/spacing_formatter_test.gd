extends "res://tests/framework/test_case.gd"
## Covers SpacingFormatter.format — canonical spacing around assignment `=` and a
## var/const type-hint `:`, while leaving strings/comments and compound operators alone.


func test_adds_spaces_around_assignment() -> void:
	assert_eq(SpacingFormatter.format("x=1"), "x = 1")
	assert_eq(SpacingFormatter.format("count  =  5"), "count = 5")


func test_normalizes_var_type_hint_colon() -> void:
	assert_eq(SpacingFormatter.format("var x:int"), "var x: int")
	assert_eq(SpacingFormatter.format("const N:int = 1"), "const N: int = 1")


func test_leaves_compound_and_compare_operators_alone() -> void:
	# `==`, `:=`, `+=`, `=>` are not assignment `=` and must be untouched.
	assert_eq(SpacingFormatter.format("if a==b:"), "if a==b:")
	assert_eq(SpacingFormatter.format("var x:=1"), "var x:=1")
	assert_eq(SpacingFormatter.format("a+=1"), "a+=1")


func test_lines_with_strings_or_comments_are_untouched() -> void:
	assert_eq(SpacingFormatter.format("var s=\"a=b\""), "var s=\"a=b\"")
	assert_eq(SpacingFormatter.format("x=1  # note=here"), "x=1  # note=here")


func test_idempotent_on_already_formatted_line() -> void:
	var once := SpacingFormatter.format("var x:int")
	assert_eq(SpacingFormatter.format(once), once)
