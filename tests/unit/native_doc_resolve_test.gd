extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine.native_symbol_at — resolving the symbol under the caret to an engine
## documentation target {cls, member}. Drives F12-to-docs and the hover card. No project setup
## needed: native (ClassDB) resolution is self-contained.

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()


func test_member_access_on_typed_receiver() -> void:
	var text := "var s: Sprite2D\ns.texture"
	var target := _engine.native_symbol_at(text, "", 1, 5)  # caret inside "texture"
	assert_eq(target.get("cls", ""), "Sprite2D")
	assert_eq(target.get("member", ""), "texture")


func test_bare_engine_class_name() -> void:
	var target := _engine.native_symbol_at("Sprite2D", "", 0, 3)
	assert_eq(target.get("cls", ""), "Sprite2D")
	assert_eq(target.get("member", ""), "")


func test_member_inherited_from_self_base() -> void:
	var text := "extends Node\nfunc _ready():\n\tprint(name)"
	var target := _engine.native_symbol_at(text, "", 2, 8)  # caret inside "name"
	assert_eq(target.get("cls", ""), "Node")
	assert_eq(target.get("member", ""), "name")


func test_local_variable_is_not_a_native_target() -> void:
	# A locally-declared symbol has project source (found by locate_definition), so it's not native.
	var target := _engine.native_symbol_at("var x: int\nx", "", 1, 1)
	assert_true(target.is_empty())


func test_empty_when_no_identifier() -> void:
	assert_true(_engine.native_symbol_at("\t", "", 0, 1).is_empty())
