extends "res://tests/framework/test_case.gd"
## Covers StringTypeConvert — converts a var/const declaration between StringName and String,
## pinning an explicit type so the literal-widening can't re-promote it.


func test_to_string_from_explicit_stringname() -> void:
	assert_eq(StringTypeConvert.to_string_decl("var x: StringName = &\"hi\""), "var x: String = \"hi\"")


func test_to_string_from_inferred_stringname_literal() -> void:
	assert_eq(StringTypeConvert.to_string_decl("var x := &\"hi\""), "var x: String = \"hi\"")


func test_to_string_ignores_non_stringname() -> void:
	assert_eq(StringTypeConvert.to_string_decl("var x: int = 1"), "")


func test_to_stringname_from_explicit_string() -> void:
	assert_eq(StringTypeConvert.to_stringname_decl("var x: String = \"hi\""), "var x: StringName = &\"hi\"")


func test_to_stringname_from_inferred_string_literal() -> void:
	assert_eq(StringTypeConvert.to_stringname_decl("var x := \"hi\""), "var x: StringName = &\"hi\"")


func test_to_stringname_ignores_non_string() -> void:
	assert_eq(StringTypeConvert.to_stringname_decl("var x: int = 1"), "")
