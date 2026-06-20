extends "res://tests/framework/test_case.gd"
## Covers TypeResolver.resolve — receiver expression -> type name (self, engine classes, project
## classes, locally-declared typed vars).

var _index: ProjectClassIndex


func before_test() -> void:
	_index = ProjectClassIndex.new()


func test_self_resolves_to_extends_base() -> void:
	assert_eq(TypeResolver.resolve("extends Node2D", "self", _index), "Node2D")


func test_self_without_extends_defaults_to_refcounted() -> void:
	assert_eq(TypeResolver.resolve("", "self", _index), "RefCounted")


func test_engine_class_resolves_to_itself() -> void:
	assert_eq(TypeResolver.resolve("", "Node", _index), "Node")


func test_project_class_resolves_to_itself() -> void:
	_index.update_file("res://foo.gd", "class_name Foo\nextends Node")
	assert_eq(TypeResolver.resolve("", "Foo", _index), "Foo")


func test_local_typed_var_resolves_to_declared_type() -> void:
	assert_eq(TypeResolver.resolve("var hp: int = 5", "hp", _index), "int")


func test_unknown_receiver_is_empty() -> void:
	assert_eq(TypeResolver.resolve("", "mystery", _index), "")
