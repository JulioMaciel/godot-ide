extends "res://tests/framework/test_case.gd"
## Covers EditorGroup.has()/is_empty() — must OR/AND across all three tab-kind dicts
## (views, doc_views, settings_views), not just the code-view dict.

var _group: EditorGroup


func after_test() -> void:
	if is_instance_valid(_group):
		_group.free()


func _new_group() -> EditorGroup:
	_group = EditorGroup.new()
	return _group


func test_has_true_for_code_view_path() -> void:
	var group := _new_group()
	group.views["res://a.gd"] = null
	assert_true(group.has("res://a.gd"))


func test_has_true_for_doc_view_path() -> void:
	var group := _new_group()
	group.doc_views["godot-doc://Sprite2D"] = null
	assert_true(group.has("godot-doc://Sprite2D"))


func test_has_true_for_settings_view_path() -> void:
	var group := _new_group()
	group.settings_views["godot-settings://Settings"] = null
	assert_true(group.has("godot-settings://Settings"))


func test_has_false_for_unknown_path() -> void:
	var group := _new_group()
	assert_false(group.has("res://nope.gd"))


func test_is_empty_true_by_default() -> void:
	var group := _new_group()
	assert_true(group.is_empty())


func test_is_empty_false_when_only_settings_view_present() -> void:
	var group := _new_group()
	group.settings_views["godot-settings://Settings"] = null
	assert_false(group.is_empty())


func test_is_empty_false_when_only_doc_view_present() -> void:
	var group := _new_group()
	group.doc_views["godot-doc://Sprite2D"] = null
	assert_false(group.is_empty())
