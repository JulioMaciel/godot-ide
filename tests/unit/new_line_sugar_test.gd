extends "res://tests/framework/test_case.gd"
## Covers NewLineSugar.expand — a fresh-line prefix expands to the predicted keyword with a
## caret offset, or {} for a non-trigger.


func test_expands_known_prefixes() -> void:
	var v := NewLineSugar.expand("v")
	assert_eq(v["text"], "var ")
	assert_eq(v["caret"], 4)

	var f := NewLineSugar.expand("f")
	assert_eq(f["text"], "func () -> void:")  # return type forced to void by default
	assert_eq(f["caret"], 5)  # caret before "(" to type the name

	var iff := NewLineSugar.expand("if")
	assert_eq(iff["text"], "if :")
	assert_eq(iff["caret"], 3)


func test_unknown_prefix_returns_empty() -> void:
	assert_empty(NewLineSugar.expand("xyz"))
	assert_empty(NewLineSugar.expand(""))
