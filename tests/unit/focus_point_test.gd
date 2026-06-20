extends "res://tests/framework/test_case.gd"
## Covers the FocusPoint data class — one navigation-history entry (path/caret).


func test_holds_fields() -> void:
	var p := FocusPoint.new("res://a.gd", Vector2i(3, 5))
	assert_eq(p.path, "res://a.gd")
	assert_eq(p.caret, Vector2i(3, 5))
