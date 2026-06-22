extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine.signature_at — resolving the call enclosing the caret to a signature
## descriptor {name, params, return_type, active} for the parameter-hint popup. Source GDScript
## functions only (current file, self-base, and project receivers); engine methods aren't covered yet.

var _engine: CompletionEngine

const _FOO := "class_name Foo\nextends Node\nfunc attack(target: Node, power: int) -> Vector2:\n\tpass"


func before_test() -> void:
	_engine = CompletionEngine.new()
	_engine.refresh_file("res://foo.gd", _FOO)
	_engine.set_text_provider(func(p: String) -> String: return _FOO if p == "res://foo.gd" else "")


func test_current_file_call_first_argument() -> void:
	var doc := "func deal(amount: int, kind: String) -> void:\n\tpass\nfunc use():\n\tdeal("
	var sig := _engine.signature_at(doc, 3, 6)  # caret right after `deal(`
	assert_eq(sig.get("name", ""), "deal")
	assert_eq(sig.get("return_type", ""), "void")
	assert_eq(sig.get("active", -1), 0)
	var params: Array = sig.get("params", [])
	assert_size(params, 2)
	assert_eq(params[0].name, "amount")
	assert_eq(params[0].type, "int")


func test_active_argument_advances_past_commas() -> void:
	var doc := "func deal(amount: int, kind: String) -> void:\n\tpass\nfunc use():\n\tdeal(1, "
	var sig := _engine.signature_at(doc, 3, 9)  # after the comma -> second parameter
	assert_eq(sig.get("active", -1), 1)


func test_comma_inside_string_does_not_advance() -> void:
	var doc := "func deal(amount: int, kind: String) -> void:\n\tpass\nfunc use():\n\tdeal(\"a, b\", "
	var sig := _engine.signature_at(doc, 3, 14)  # the comma in "a, b" must not count
	assert_eq(sig.get("active", -1), 1)


func test_receiver_method_on_project_type() -> void:
	var doc := "func use():\n\tvar f := Foo.new()\n\tf.attack("
	var sig := _engine.signature_at(doc, 2, 10)  # caret right after `f.attack(`
	assert_eq(sig.get("name", ""), "attack")
	assert_eq(sig.get("return_type", ""), "Vector2")
	var params: Array = sig.get("params", [])
	assert_size(params, 2)
	assert_eq(params[1].name, "power")


func test_nested_call_resolves_inner() -> void:
	var doc := "func deal(amount: int) -> void:\n\tpass\nfunc use():\n\tdeal(int("
	var sig := _engine.signature_at(doc, 3, 10)  # caret inside the inner int( ... but int is unknown
	# `int(` isn't a resolvable source function, so no signature (the inner call shadows the outer).
	assert_true(sig.is_empty())


func test_not_inside_a_call_is_empty() -> void:
	assert_true(_engine.signature_at("var x := 1", 0, 9).is_empty())


func test_unknown_function_is_empty() -> void:
	assert_true(_engine.signature_at("func use():\n\tnope(", 1, 6).is_empty())


func test_array_literal_is_not_a_call() -> void:
	var doc := "func use():\n\tvar a := [1, "
	assert_true(_engine.signature_at(doc, 1, 14).is_empty())
