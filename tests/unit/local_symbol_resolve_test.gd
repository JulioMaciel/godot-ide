extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine.local_symbol_at — resolving the identifier under the mouse to a project
## value-symbol descriptor {name, kind, type, value} for the hover type card. Complements
## native_doc_resolve_test (engine symbols); this is the local var/const/parameter fallback.

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()


func test_explicitly_typed_var() -> void:
	var sym := _engine.local_symbol_at("var count: int = 3\ncount", 1, 2)
	assert_eq(sym.get("name", ""), "count")
	assert_eq(sym.get("kind", ""), "variable")
	assert_eq(sym.get("type", ""), "int")


func test_constant_carries_kind_and_value() -> void:
	var sym := _engine.local_symbol_at("const MAX := 99\nMAX", 1, 1)
	assert_eq(sym.get("kind", ""), "constant")
	assert_eq(sym.get("type", ""), "int")
	assert_eq(sym.get("value", ""), "99")


func test_inferred_var_from_literal() -> void:
	var sym := _engine.local_symbol_at("var name := \"hi\"\nname", 1, 2)
	assert_eq(sym.get("type", ""), "String")


func test_inferred_var_from_constructor() -> void:
	var sym := _engine.local_symbol_at("var s := Sprite2D.new()\ns", 1, 1)
	assert_eq(sym.get("type", ""), "Sprite2D")


func test_typed_parameter() -> void:
	var src := "func deal(amount: int) -> void:\n\tamount"
	var sym := _engine.local_symbol_at(src, 1, 4)
	assert_eq(sym.get("name", ""), "amount")
	assert_eq(sym.get("kind", ""), "parameter")
	assert_eq(sym.get("type", ""), "int")


func test_untyped_var_yields_card_without_type() -> void:
	var sym := _engine.local_symbol_at("var loose\nloose", 1, 2)
	assert_eq(sym.get("kind", ""), "variable")
	assert_eq(sym.get("type", ""), "")


func test_member_access_is_left_to_native_resolver() -> void:
	# `texture` after a `.` is a member chain — native_symbol_at owns it, so local returns {}.
	assert_true(_engine.local_symbol_at("var s: Sprite2D\ns.texture", 1, 6).is_empty())


func test_bare_type_name_is_not_a_value_symbol() -> void:
	assert_true(_engine.local_symbol_at("var s: Sprite2D", 0, 9).is_empty())


func test_unknown_identifier_is_empty() -> void:
	assert_true(_engine.local_symbol_at("print(whatever)", 0, 9).is_empty())


func test_empty_when_no_identifier() -> void:
	assert_true(_engine.local_symbol_at("\t", 0, 1).is_empty())


func test_doc_comment_above_declaration_is_captured() -> void:
	var sym := _engine.local_symbol_at("## How many lives remain.\nvar lives := 3\nlives", 2, 2)
	assert_eq(sym.get("doc", ""), "How many lives remain.")


func test_multiline_doc_comment_joins_into_one_string() -> void:
	var sym := _engine.local_symbol_at("## First line.\n## Second line.\nvar x := 1\nx", 3, 1)
	assert_eq(sym.get("doc", ""), "First line. Second line.")


func test_untyped_parameter_is_skipped() -> void:
	# An untyped param has no type to show — defer to nothing rather than a typeless card.
	assert_true(_engine.local_symbol_at("func f(x):\n\tx", 1, 1).is_empty())
