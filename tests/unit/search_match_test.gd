extends "res://tests/framework/test_case.gd"
## Covers the SearchMatch data class — one project-search hit (path/line/column/preview).


func test_holds_fields() -> void:
	var m := SearchMatch.new("res://a.gd", 3, 5, "var x := 1")
	assert_eq(m.path, "res://a.gd")
	assert_eq(m.line, 3)
	assert_eq(m.column, 5)
	assert_eq(m.preview, "var x := 1")
