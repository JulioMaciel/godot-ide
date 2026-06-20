extends "res://tests/framework/test_case.gd"
## Covers GdCodeMask.code_only — strips trailing comments and blanks string interiors (quotes
## kept, length preserved) so regex lints/fixes only ever see real code.


func test_strips_trailing_comment() -> void:
	assert_eq(GdCodeMask.code_only("x = 1  # comment"), "x = 1  ")
	assert_eq(GdCodeMask.code_only("# whole line"), "")


func test_blanks_string_interior_keeping_quotes_and_length() -> void:
	assert_eq(GdCodeMask.code_only("a = \"hello\""), "a = \"     \"")
	assert_eq(GdCodeMask.code_only("d[\"key\"] = 1"), "d[\"   \"] = 1")


func test_apostrophe_string_blanked() -> void:
	assert_eq(GdCodeMask.code_only("'it'"), "'  '")


func test_hash_inside_string_is_not_a_comment() -> void:
	assert_eq(GdCodeMask.code_only("\"a#b\""), "\"   \"")
