extends "res://tests/framework/test_case.gd"
## Covers EditorGroupTree — the split-layout binary tree (group_count, split, remove, lookup,
## group_created). Operates on detached nodes (no live tree needed for the structural logic).

var _tree: EditorGroupTree
var _created := 0


func after_test() -> void:
	if is_instance_valid(_tree):
		if is_instance_valid(_tree.holder()):
			_tree.holder().free()  # frees all groups/containers
		_tree.free()


func _new_tree() -> EditorGroupTree:
	_tree = EditorGroupTree.new()
	_created = 0
	_tree.group_created.connect(func(_g: EditorGroup) -> void: _created += 1)
	return _tree


func test_create_root_yields_one_group() -> void:
	var tree := _new_tree()
	var root := tree.create_root()
	assert_not_null(root)
	assert_eq(tree.group_count(), 1)
	assert_true(tree.holder() is Control)
	assert_eq(_created, 1)


func test_split_adds_a_group() -> void:
	var tree := _new_tree()
	var root := tree.create_root()
	var sibling := tree.split(root, true, true)
	assert_eq(tree.group_count(), 2)
	assert_not_null(sibling)
	assert_has(tree.groups(), sibling)
	assert_eq(_created, 2)  # root + the split's new group


func test_nested_split_yields_three_groups() -> void:
	var tree := _new_tree()
	var root := tree.create_root()
	var second := tree.split(root, true, true)
	tree.split(second, false, true)
	assert_eq(tree.group_count(), 3)


func test_remove_collapses_back() -> void:
	var tree := _new_tree()
	var root := tree.create_root()
	var sibling := tree.split(root, true, true)
	tree.remove(sibling)
	assert_eq(tree.group_count(), 1)


func test_remove_never_drops_last_group() -> void:
	var tree := _new_tree()
	var root := tree.create_root()
	tree.remove(root)  # only group -> must be a no-op
	assert_eq(tree.group_count(), 1)


func test_lookup_of_unknown_path() -> void:
	var tree := _new_tree()
	tree.create_root()
	assert_null(tree.group_of("res://nope.gd"))
	assert_false(tree.has_path("res://nope.gd"))
