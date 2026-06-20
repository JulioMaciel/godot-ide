extends "res://tests/framework/test_case.gd"
## Covers MatchFill.fill — splices the missing `match` case branches (each with a `pass`),
## skips cases already written, and reports the caret line on the first new branch.


func test_adds_only_missing_cases() -> void:
	var text := "match state:\n\tIDLE:\n\t\tpass"
	var result := MatchFill.fill(text, 0, PackedStringArray(["IDLE", "RUN"]))
	assert_eq(result["text"], "match state:\n\tIDLE:\n\t\tpass\n\tRUN:\n\t\tpass")
	assert_eq(result["caret_line"], 4)


func test_returns_empty_when_all_cases_present() -> void:
	var text := "match state:\n\tIDLE:\n\t\tpass\n\tRUN:\n\t\tpass"
	assert_empty(MatchFill.fill(text, 0, PackedStringArray(["IDLE", "RUN"])))


func test_invalid_header_line_returns_empty() -> void:
	assert_empty(MatchFill.fill("match x:", 99, PackedStringArray(["A"])))
