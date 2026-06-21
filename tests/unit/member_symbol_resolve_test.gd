extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine.member_symbol_at — resolving `receiver.member` to a PROJECT member descriptor
## {name, kind, type, value, owner} for the hover type card. Engine members return {} (native_symbol_at
## owns their rich doc card); only user-declared members are claimed here.

var _engine: CompletionEngine

const _FOO := "class_name Foo\nextends Node\n## The creature's hit points.\nvar health: int\nfunc attack() -> Vector2:\n\tpass\nsignal died\nconst MAX := 9"


func before_test() -> void:
	_engine = CompletionEngine.new()
	_engine.refresh_file("res://foo.gd", _FOO)
	_engine.set_text_provider(func(p: String) -> String: return _FOO if p == "res://foo.gd" else "")


func test_project_field_resolves_type_and_owner() -> void:
	var sym := _engine.member_symbol_at("var f := Foo.new()\nf.health", 1, 4)
	assert_eq(sym.get("name", ""), "health")
	assert_eq(sym.get("kind", ""), "variable")
	assert_eq(sym.get("type", ""), "int")
	assert_eq(sym.get("owner", ""), "Foo")


func test_project_method_kind_and_return_type() -> void:
	var sym := _engine.member_symbol_at("var f := Foo.new()\nf.attack", 1, 4)
	assert_eq(sym.get("kind", ""), "method")
	assert_eq(sym.get("type", ""), "Vector2")


func test_project_signal_kind() -> void:
	var sym := _engine.member_symbol_at("var f := Foo.new()\nf.died", 1, 4)
	assert_eq(sym.get("kind", ""), "signal")


func test_engine_member_is_left_to_native_resolver() -> void:
	# `name` is inherited from Node (engine) — not a project member, so {} (native shows its doc).
	assert_true(_engine.member_symbol_at("var f := Foo.new()\nf.name", 1, 4).is_empty())


func test_engine_receiver_returns_empty() -> void:
	assert_true(_engine.member_symbol_at("var s := Sprite2D.new()\ns.texture", 1, 4).is_empty())


func test_bare_identifier_is_not_member_access() -> void:
	assert_true(_engine.member_symbol_at("var f := Foo.new()\nf", 1, 1).is_empty())


func test_member_doc_comment_is_captured() -> void:
	var sym := _engine.member_symbol_at("var f := Foo.new()\nf.health", 1, 4)
	assert_eq(sym.get("doc", ""), "The creature's hit points.")


func test_self_member_of_current_file() -> void:
	var doc := "class_name Bar\nvar score: int\nfunc go():\n\tself.score"
	var sym := _engine.member_symbol_at(doc, 3, 7)
	assert_eq(sym.get("name", ""), "score")
	assert_eq(sym.get("type", ""), "int")
	assert_eq(sym.get("owner", ""), "Bar")
