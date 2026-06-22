extends "res://tests/framework/test_case.gd"
## Covers ProjectClassIndex — maps each project `class_name` to its file + base type. Tests use
## update_file (in-memory) to avoid scanning the real project tree.

var _index: ProjectClassIndex


const _ROOT := "res://proj"  # a fake (non-existent) root so build() just records the strenum dir
const _STRENUM_DIR := "res://proj/strenum"


func before_test() -> void:
	_index = ProjectClassIndex.new()
	_index.build(_ROOT)  # sets the strenum folder (no scan — the dir doesn't exist)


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
	# A class_name file under strenum/ is a strenum (folder-based detection).
	_index.update_file(_STRENUM_DIR + "/direction.gd", "class_name Direction\nconst north: StringName = &\"direction_north\"")
	assert_has(_index.strenum_names(), "Direction")


func test_same_class_outside_strenum_folder_is_not_a_strenum() -> void:
	# Identical content outside strenum/ is just a normal class — detection is folder-based, not content.
	_index.update_file("res://proj/direction.gd", "class_name Direction\nconst north: StringName = &\"direction_north\"")
	assert_false(_index.is_strenum("Direction"))
	assert_has(_index.class_names(), "Direction")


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
	_index.update_file(_STRENUM_DIR + "/direction.gd", "class_name Direction\nconst north: StringName = &\"direction_north\"")
	_index.update_file("res://proj/player.gd", "class_name Player\nextends Node")
	assert_true(_index.is_strenum("Direction"))
	assert_false(_index.is_strenum("Player"))


func test_is_strenum_path_by_folder() -> void:
	assert_true(_index.is_strenum_path(_STRENUM_DIR + "/quality.gd"))
	assert_false(_index.is_strenum_path("res://proj/quality.gd"))


func test_strenum_cleared_when_class_removed() -> void:
	_index.update_file(_STRENUM_DIR + "/quality.gd", "class_name Quality\nconst rare: StringName = &\"quality_rare\"")
	assert_true(_index.is_strenum("Quality"))
	_index.update_file(_STRENUM_DIR + "/quality.gd", "extends RefCounted")  # class_name removed
	assert_false(_index.is_strenum("Quality"))
