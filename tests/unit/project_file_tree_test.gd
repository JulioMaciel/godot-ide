extends "res://tests/framework/node_test_case.gd"
## Covers ProjectFileTree's class-colour row tinting: a file declaring a class_name takes its class
## colour; files without one keep the depth "rainbow" colour. Uses a throwaway user:// tree on disk.

const ROOT := "user://gdide_filetree_color_test"
var _tree: ProjectFileTree


func before_test() -> void:
	super.before_test()
	_rmtree(ROOT)  # clean any leftovers from a crashed run
	DirAccess.make_dir_recursive_absolute(ROOT)
	_write(ROOT + "/creature.gd", "class_name Creature\nextends Node")
	_write(ROOT + "/plain.gd", "extends Node")
	DirAccess.make_dir_recursive_absolute(ROOT + "/sub")
	_tree = ProjectFileTree.new()
	_mount(_tree)


func after_test() -> void:
	_rmtree(ROOT)
	FolderColorStore.clear_preview()  # static state must not leak between tests
	super.after_test()


func test_class_file_row_uses_class_colour() -> void:
	var class_colour := Color(0.2, 0.6, 1.0)
	_tree.set_class_color_resolver(func(path: String) -> Color:
		return class_colour if path.get_file() == "creature.gd" else Color(0, 0, 0, 0))
	_tree.set_root(ROOT)
	var creature := _find_leaf("creature")
	var plain := _find_leaf("plain")
	assert_not_null(creature)
	assert_not_null(plain)
	assert_eq(creature.get_custom_color(0), class_colour)
	assert_ne(plain.get_custom_color(0), class_colour)  # falls back to the depth "rainbow" colour


func test_recolor_reapplies_without_rebuild() -> void:
	var first := Color(0.2, 0.6, 1.0)
	var second := Color(0.9, 0.3, 0.1)
	# member flag swap not needed — return a different colour by reading the store-like closure value.
	_tree.set_class_color_resolver(func(path: String) -> Color:
		return first if path.get_file() == "creature.gd" else Color(0, 0, 0, 0))
	_tree.set_root(ROOT)
	assert_eq(_find_leaf("creature").get_custom_color(0), first)
	_tree.set_class_color_resolver(func(path: String) -> Color:
		return second if path.get_file() == "creature.gd" else Color(0, 0, 0, 0))
	_tree.recolor()
	assert_eq(_find_leaf("creature").get_custom_color(0), second)


func test_folder_with_color_override_uses_it() -> void:
	var folder_colour := Color(0.2, 0.6, 1.0)  # round-trips exactly through the hex-string store
	FolderColorStore.set_color(ROOT + "/sub", folder_colour)
	_tree.set_root(ROOT)
	var sub := _find_leaf("sub")
	assert_not_null(sub)
	assert_eq(sub.get_custom_color(0), folder_colour)


func test_recolor_reflects_new_folder_color() -> void:
	_tree.set_root(ROOT)
	var default_colour := _find_leaf("sub").get_custom_color(0)
	var folder_colour := Color(0.2, 0.6, 1.0)  # round-trips exactly through the hex-string store
	FolderColorStore.set_color(ROOT + "/sub", folder_colour)
	_tree.recolor()
	assert_eq(_find_leaf("sub").get_custom_color(0), folder_colour)
	assert_ne(_find_leaf("sub").get_custom_color(0), default_colour)


func test_current_color_of_matches_rendered_row_with_no_override() -> void:
	_tree.set_root(ROOT)
	assert_eq(_tree.current_color_of(ROOT + "/sub"), _find_leaf("sub").get_custom_color(0))


func test_current_color_of_reports_override() -> void:
	var folder_colour := Color(0.2, 0.6, 1.0)  # round-trips exactly through the hex-string store
	FolderColorStore.set_color(ROOT + "/sub", folder_colour)
	_tree.set_root(ROOT)
	assert_eq(_tree.current_color_of(ROOT + "/sub"), folder_colour)


func test_current_color_of_unknown_path_is_white() -> void:
	_tree.set_root(ROOT)
	assert_eq(_tree.current_color_of(ROOT + "/missing"), Color.WHITE)


# --- Per-file emoji icon prefix on leaf rows ---

func test_leaf_shows_icon_prefix() -> void:
	FileIconStore.set_icon(ROOT + "/creature.gd", "🎮")
	_tree.set_root(ROOT)
	assert_eq(_find_leaf_by_path(ROOT + "/creature.gd").get_text(0), "🎮 creature")
	assert_eq(_find_leaf("plain").get_text(0), "plain")  # no icon -> base name only


func test_relabel_picks_up_new_icon_in_place() -> void:
	_tree.set_root(ROOT)
	assert_eq(_find_leaf("creature").get_text(0), "creature")  # no icon yet
	FileIconStore.set_icon(ROOT + "/creature.gd", "🎮")
	_tree.relabel()
	assert_eq(_find_leaf_by_path(ROOT + "/creature.gd").get_text(0), "🎮 creature")


func _find_leaf_by_path(path: String) -> TreeItem:
	var root := _tree.get_root()
	if root == null:
		return null
	var child := root.get_first_child()
	while child != null:
		if child.get_metadata(0) == path:
			return child
		child = child.get_next()
	return null


func _find_leaf(basename: String) -> TreeItem:
	var root := _tree.get_root()
	if root == null:
		return null
	var child := root.get_first_child()
	while child != null:
		if child.get_text(0) == basename:
			return child
		child = child.get_next()
	return null
