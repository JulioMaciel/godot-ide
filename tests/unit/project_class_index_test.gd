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


func test_class_name_of_path_reverse_lookup() -> void:
	_index.update_file("res://foo.gd", "class_name Foo\nextends Node")
	assert_eq(_index.class_name_of_path("res://foo.gd"), "Foo")
	assert_eq(_index.class_name_of_path("res://none.gd"), "")  # file declares no class


func test_class_name_of_path_clears_when_class_removed() -> void:
	_index.update_file("res://a.gd", "class_name A\nextends Node")
	_index.update_file("res://a.gd", "extends Node")  # class_name removed on edit
	assert_eq(_index.class_name_of_path("res://a.gd"), "")


func test_is_strenum_for_holder() -> void:
	_index.update_file("res://d.gd", "class_name Direction\nconst all: Array[StringName] = [north]")
	_index.update_file("res://p.gd", "class_name Player\nextends Node")
	assert_true(_index.is_strenum("Direction"))
	assert_false(_index.is_strenum("Player"))


func test_inner_strenum_registered_and_cleared() -> void:
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\""
	_index.update_file("res://enums.gd", enums)
	assert_true(_index.is_inner_strenum("Enums.Quality"))
	assert_has(_index.inner_strenum_names(), "Enums.Quality")
	# The container itself is a plain namespace, not a string-enum.
	assert_false(_index.is_strenum("Enums"))
	# Re-editing the file (inner enum removed) clears the stale qualified entry.
	_index.update_file("res://enums.gd", "class_name Enums\nvar x := 1")
	assert_false(_index.is_inner_strenum("Enums.Quality"))
