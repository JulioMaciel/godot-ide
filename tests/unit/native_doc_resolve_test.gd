extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine.native_symbol_at — resolving the symbol under the caret to a documentation
## target {cls, member}. Drives F12-to-docs and the hover card across engine classes, builtin types
## and globals. Members resolve to their declaring class. Runs against the bundled doc XML.

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()


func test_member_access_on_class_receiver() -> void:
	var target := _engine.native_symbol_at("var s: Sprite2D\ns.texture", "", 1, 5)
	assert_eq(target.get("cls", ""), "Sprite2D")
	assert_eq(target.get("member", ""), "texture")


func test_member_access_resolves_to_declaring_class() -> void:
	# position is inherited from Node2D, so F12 should target Node2D's page.
	var target := _engine.native_symbol_at("var s: Sprite2D\ns.position", "", 1, 6)
	assert_eq(target.get("cls", ""), "Node2D")
	assert_eq(target.get("member", ""), "position")


func test_member_access_on_assignment_line() -> void:
	# Receiver is the trailing chain `s`, not the whole `var t := s` prefix.
	var target := _engine.native_symbol_at("var s: Sprite2D\nvar t := s.texture", "", 1, 13)
	assert_eq(target.get("cls", ""), "Sprite2D")
	assert_eq(target.get("member", ""), "texture")


func test_builtin_member_access() -> void:
	var target := _engine.native_symbol_at("var s: String\ns.capitalize", "", 1, 6)
	assert_eq(target.get("cls", ""), "String")
	assert_eq(target.get("member", ""), "capitalize")


func test_bare_engine_class_name() -> void:
	var target := _engine.native_symbol_at("Sprite2D", "", 0, 3)
	assert_eq(target.get("cls", ""), "Sprite2D")
	assert_eq(target.get("member", ""), "")


func test_bare_builtin_type_name() -> void:
	# The case from the bug report: a builtin type must resolve (it isn't a ClassDB class).
	var target := _engine.native_symbol_at("var x: String = \"hi\"", "", 0, 9)
	assert_eq(target.get("cls", ""), "String")
	assert_eq(target.get("member", ""), "")


func test_global_function() -> void:
	var target := _engine.native_symbol_at("print(name)", "", 0, 2)
	assert_eq(target.get("cls", ""), "@GlobalScope")
	assert_eq(target.get("member", ""), "print")


func test_member_inherited_from_self_base() -> void:
	var target := _engine.native_symbol_at("extends Node\nfunc _ready():\n\tprint(name)", "", 2, 8)
	assert_eq(target.get("cls", ""), "Node")
	assert_eq(target.get("member", ""), "name")


func test_local_variable_is_not_a_doc_target() -> void:
	assert_true(_engine.native_symbol_at("var x: int\nx", "", 1, 1).is_empty())


func test_empty_when_no_identifier() -> void:
	assert_true(_engine.native_symbol_at("\t", "", 0, 1).is_empty())
