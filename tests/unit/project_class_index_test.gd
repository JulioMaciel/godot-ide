extends "res://tests/framework/test_case.gd"
## Covers ProjectClassIndex — maps each project `class_name` to its file + base type. Tests use
## update_file (in-memory) to avoid scanning the real project tree.

var _index: ProjectClassIndex


func before_test() -> void:
	_index = ProjectClassIndex.new()


func test_update_file_registers_class_path_and_base() -> void:
	_index.update_file("res://foo.gd", "class_name Foo\nextends Node")
	assert_eq(_index.path_of("Foo"), "res://foo.gd")
	assert_eq(_index.base_of("Foo"), "Node")
	assert_has(_index.class_names(), "Foo")


func test_update_file_replaces_stale_class_for_same_path() -> void:
	_index.update_file("res://a.gd", "class_name A\nextends Node")
	_index.update_file("res://a.gd", "class_name B\nextends Node2D")
	assert_eq(_index.path_of("A"), "")          # old mapping dropped
	assert_eq(_index.path_of("B"), "res://a.gd")


func test_string_enum_holder_recognized() -> void:
	_index.update_file("res://d.gd", "class_name Direction\nconst all: Array[StringName] = [north]")
	assert_has(_index.strenum_names(), "Direction")


func test_unknown_class_path_is_empty() -> void:
	assert_eq(_index.path_of("Nope"), "")
