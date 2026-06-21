extends "res://tests/framework/test_case.gd"
## Covers ReturnTypeSugar — the func-header transforms behind the "force a return type" feature:
## needs_void / with_void (the Enter-trigger auto `-> void`) and return_type_span / replace_return_type
## (the right-click picker's detection + apply).


func test_needs_void_on_bare_header() -> void:
	assert_true(ReturnTypeSugar.needs_void("func foo():"))
	assert_true(ReturnTypeSugar.needs_void("func foo(a, b):"))
	assert_true(ReturnTypeSugar.needs_void("\tfunc method():"))
	assert_true(ReturnTypeSugar.needs_void("static func make():"))
	assert_true(ReturnTypeSugar.needs_void("func foo(x: int = bar()):"))  # `)` in a default arg


func test_needs_void_false_when_already_typed() -> void:
	assert_false(ReturnTypeSugar.needs_void("func foo() -> void:"))
	assert_false(ReturnTypeSugar.needs_void("func foo() -> int:"))
	assert_false(ReturnTypeSugar.needs_void("func f() -> Array[int]:"))


func test_needs_void_false_on_non_headers() -> void:
	assert_false(ReturnTypeSugar.needs_void("var x = 1"))
	assert_false(ReturnTypeSugar.needs_void("func square(x) => x * x"))  # one-liner, no trailing :
	assert_false(ReturnTypeSugar.needs_void("func foo(): pass"))         # inline body, not a bare header
	assert_false(ReturnTypeSugar.needs_void("\tpass"))


func test_with_void_inserts_arrow() -> void:
	assert_eq(ReturnTypeSugar.with_void("func foo():"), "func foo() -> void:")
	assert_eq(ReturnTypeSugar.with_void("\tfunc bar(a: int):"), "\tfunc bar(a: int) -> void:")
	assert_eq(ReturnTypeSugar.with_void("static func baz():"), "static func baz() -> void:")


func test_with_void_drops_trailing_space() -> void:
	assert_eq(ReturnTypeSugar.with_void("func foo():   "), "func foo() -> void:")


func test_with_void_passthrough_on_non_header() -> void:
	assert_eq(ReturnTypeSugar.with_void("var x = 1"), "var x = 1")


func test_return_type_span_locates_token() -> void:
	var span := ReturnTypeSugar.return_type_span("func foo() -> int:")
	assert_eq(span["type"], "int")
	assert_eq(span["start"], 14)
	assert_eq(span["end"], 17)


func test_return_type_span_void_and_typed_array() -> void:
	assert_eq(ReturnTypeSugar.return_type_span("func foo() -> void:")["type"], "void")
	assert_eq(ReturnTypeSugar.return_type_span("func f() -> Array[int]:")["type"], "Array[int]")
	assert_eq(ReturnTypeSugar.return_type_span("\tstatic func g() -> StringName:")["type"], "StringName")


func test_return_type_span_empty_without_return() -> void:
	assert_empty(ReturnTypeSugar.return_type_span("func foo():"))
	assert_empty(ReturnTypeSugar.return_type_span("var x = 1"))


func test_replace_return_type() -> void:
	assert_eq(ReturnTypeSugar.replace_return_type("func foo() -> void:", "int"), "func foo() -> int:")
	assert_eq(ReturnTypeSugar.replace_return_type("\tstatic func b() -> void:", "StringName"),
		"\tstatic func b() -> StringName:")


func test_replace_return_type_passthrough_on_non_typed_header() -> void:
	assert_eq(ReturnTypeSugar.replace_return_type("func foo():", "int"), "func foo():")
