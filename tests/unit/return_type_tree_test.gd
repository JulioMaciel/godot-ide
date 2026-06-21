extends "res://tests/framework/node_test_case.gd"
## Drag/drop dispatch on ReturnTypeTree. get_item_at_position / get_drop_section_at_position are
## unreliable headless (see CLAUDE.md drag & drop gotcha), so this drives the position-independent
## _can_drop_at / _drop_at / _get_drag_data directly rather than simulating real mouse input.

var _tree: ReturnTypeTree
var _got_from: Array
var _got_to: Array
var _got_section: int


func before_test() -> void:
	_tree = ReturnTypeTree.new()
	_mount(_tree)
	_got_from = []
	_got_to = []
	_got_section = -99
	_tree.rows_dropped.connect(_on_dropped)


func _on_dropped(from_paths: Array, to_path: Array, section: int) -> void:
	_got_from = from_paths
	_got_to = to_path
	_got_section = section


func test_can_drop_at_requires_target_and_payload() -> void:
	var item := _tree.create_item()
	assert_false(_tree._can_drop_at(null, {paths = [[0]]}))
	assert_false(_tree._can_drop_at(item, "not a dict"))
	assert_true(_tree._can_drop_at(item, {paths = [[0]]}))


func test_drop_at_emits_rows_dropped_with_target_path_and_section() -> void:
	var target := _tree.create_item()
	target.set_metadata(0, [2])
	_tree._drop_at(target, {paths = [[0], [1]]}, 1)
	assert_eq(_got_from, [[0], [1]] as Array)
	assert_eq(_got_to, [2] as Array)
	assert_eq(_got_section, 1)


func test_drop_at_ignores_missing_target_or_metadata() -> void:
	_tree._drop_at(null, {paths = [[0]]}, 0)
	assert_eq(_got_from, [] as Array)  # no signal fired
	var target := _tree.create_item()  # no metadata set
	_tree._drop_at(target, {paths = [[0]]}, 0)
	assert_eq(_got_from, [] as Array)


func test_collect_drag_paths_gathers_all_multi_selected_items() -> void:
	# Drives _collect_drag_paths directly, not _get_drag_data: the latter also calls
	# set_drag_preview, which the engine only allows mid-drag (asserts gui_is_dragging()) — calling
	# it outside a real drag throws, so the pure gathering logic is split out for tests to reach.
	_tree.select_mode = Tree.SELECT_MULTI
	var root := _tree.create_item()
	var a := _tree.create_item(root)
	a.set_metadata(0, [0])
	var b := _tree.create_item(root)
	b.set_metadata(0, [1])
	a.select(0)
	b.select(0)
	assert_eq(_tree._collect_drag_paths(Vector2.ZERO), [[0], [1]] as Array)


func test_collect_drag_paths_empty_with_no_selection_and_no_hovered_item() -> void:
	# Nothing selected, and an unrendered headless Tree has no item at any screen position.
	assert_eq(_tree._collect_drag_paths(Vector2.ZERO), [] as Array)
