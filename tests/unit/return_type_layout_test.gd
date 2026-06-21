extends "res://tests/framework/test_case.gd"
## Covers ReturnTypeLayout — the pure model + edit ops behind the customizable return-type picker.


func test_default_layout_shape() -> void:
	var layout := ReturnTypeLayout.default_layout()
	assert_eq(layout[0], "void")
	assert_has(layout, "int")
	assert_has(layout, "StringName")
	assert_false("Variant" in layout)  # forced concrete types — Variant is never offered
	# Category placeholders come last, in order.
	assert_eq(layout[layout.size() - 3], ReturnTypeLayout.PH_ENUMS)
	assert_eq(layout[layout.size() - 2], ReturnTypeLayout.PH_CLASSES)
	assert_eq(layout[layout.size() - 1], ReturnTypeLayout.PH_STRENUMS)


func test_json_round_trip() -> void:
	var layout: Array = ["void", "int", ReturnTypeLayout.make_group("Vectors", ["Vector2", "Vector3"]), "@enums"]
	var back := ReturnTypeLayout.from_json(ReturnTypeLayout.to_json(layout))
	assert_eq(back[0], "void")
	assert_eq(back[1], "int")
	assert_true(ReturnTypeLayout.is_group(back[2]))
	assert_eq(ReturnTypeLayout.group_name(back[2]), "Vectors")
	assert_eq(ReturnTypeLayout.group_items(back[2]), ["Vector2", "Vector3"] as Array)
	assert_eq(back[3], "@enums")


func test_from_json_invalid_falls_back_to_default() -> void:
	assert_eq(ReturnTypeLayout.from_json(""), ReturnTypeLayout.default_layout())
	assert_eq(ReturnTypeLayout.from_json("not json {"), ReturnTypeLayout.default_layout())
	assert_eq(ReturnTypeLayout.from_json("{\"a\":1}"), ReturnTypeLayout.default_layout())  # object, not array


func test_move_top_level() -> void:
	var layout: Array = ["void", "int", "float"]
	assert_eq(ReturnTypeLayout.move(layout, [0], 1), ["int", "void", "float"] as Array)
	assert_eq(ReturnTypeLayout.move(layout, [2], -1), ["void", "float", "int"] as Array)
	# Out-of-range move is a no-op.
	assert_eq(ReturnTypeLayout.move(layout, [0], -1), layout)


func test_move_within_group() -> void:
	var layout: Array = [ReturnTypeLayout.make_group("G", ["a", "b", "c"])]
	var moved := ReturnTypeLayout.move(layout, [0, 0], 1)
	assert_eq(ReturnTypeLayout.group_items(moved[0]), ["b", "a", "c"] as Array)


func test_new_group_and_move_into_group() -> void:
	var layout: Array = ["void", "int"]
	var with_group := ReturnTypeLayout.new_group(layout, "Nums")
	assert_true(ReturnTypeLayout.is_group(with_group[2]))
	# Move "int" (index 1) into the group (index 2). Group index shifts to 1 after removal.
	var moved := ReturnTypeLayout.move_into_group(with_group, 1, 2)
	assert_eq(moved[0], "void")
	assert_eq(ReturnTypeLayout.group_items(moved[1]), ["int"] as Array)
	assert_eq(moved.size(), 2)


func test_move_out_of_group() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["a", "b"])]
	var out := ReturnTypeLayout.move_out(layout, 1, 0)  # move "a" out, after the group
	assert_eq(ReturnTypeLayout.group_items(out[1]), ["b"] as Array)
	assert_eq(out[2], "a")  # landed right after the group


func test_remove_leaf_and_group_unnests() -> void:
	assert_eq(ReturnTypeLayout.remove(["void", "int", "float"], [1]), ["void", "float"] as Array)
	# Removing a group un-nests its items into the group's slot (types aren't lost).
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["a", "b"]), "int"]
	assert_eq(ReturnTypeLayout.remove(layout, [1]), ["void", "a", "b", "int"] as Array)
	# Removing a group item drops just that item.
	assert_eq(ReturnTypeLayout.group_items(ReturnTypeLayout.remove(layout, [1, 0])[1]), ["b"] as Array)


func test_rename_group() -> void:
	var layout: Array = [ReturnTypeLayout.make_group("Old", ["a"])]
	assert_eq(ReturnTypeLayout.group_name(ReturnTypeLayout.rename_group(layout, 0, "New")[0]), "New")


func test_add_type_appends_and_dedupes() -> void:
	assert_eq(ReturnTypeLayout.add_type(["void"], "int"), ["void", "int"] as Array)
	assert_eq(ReturnTypeLayout.add_type(["void", "int"], "int"), ["void", "int"] as Array)  # already present


func test_available_types_excludes_present() -> void:
	var avail := ReturnTypeLayout.available_types(["void", "int"])
	assert_false("void" in avail)
	assert_false("int" in avail)
	assert_has(avail, "float")
	assert_has(avail, ReturnTypeLayout.PH_STRENUMS)
	assert_false("Variant" in avail)


func test_available_types_counts_nested_tokens() -> void:
	var layout: Array = [ReturnTypeLayout.make_group("G", ["Vector2"])]
	assert_false("Vector2" in ReturnTypeLayout.available_types(layout))  # present inside a group


# --- move_leaves (drag & drop) -----------------------------------------------

func test_move_leaves_reorders_top_level() -> void:
	var layout: Array = ["void", "int", "float"]
	# Drag "float" (path [2]) to land above "void" (path [0], section -1).
	var out := ReturnTypeLayout.move_leaves(layout, [[2]], [0], -1)
	assert_eq(out, ["float", "void", "int"] as Array)


func test_move_leaves_below_target() -> void:
	var layout: Array = ["void", "int", "float"]
	var out := ReturnTypeLayout.move_leaves(layout, [[0]], [1], 1)  # "void" after "int"
	assert_eq(out, ["int", "void", "float"] as Array)


func test_move_leaves_onto_group_appends() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["int"])]
	var out := ReturnTypeLayout.move_leaves(layout, [[0]], [1], 0)  # drop "void" ON the group
	assert_eq(out.size(), 1)
	assert_eq(ReturnTypeLayout.group_items(out[0]), ["int", "void"] as Array)


func test_move_leaves_onto_leaf_creates_new_group() -> void:
	var layout: Array = ["void", "int"]
	var out := ReturnTypeLayout.move_leaves(layout, [[1]], [0], 0)  # drop "int" ON "void"
	assert_eq(out.size(), 1)
	assert_true(ReturnTypeLayout.is_group(out[0]))
	assert_eq(ReturnTypeLayout.group_items(out[0]), ["void", "int"] as Array)


func test_move_leaves_multiple_into_group() -> void:
	var layout: Array = ["int", "float", "bool", ReturnTypeLayout.make_group("Nums", [])]
	var out := ReturnTypeLayout.move_leaves(layout, [[0], [1]], [3], 0)  # drag int + float into the group
	assert_eq(out.size(), 2)
	assert_eq(out[0], "bool")
	assert_eq(ReturnTypeLayout.group_items(out[1]), ["int", "float"] as Array)


func test_move_leaves_onto_nested_leaf_joins_its_group() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["int"])]
	var out := ReturnTypeLayout.move_leaves(layout, [[0]], [1, 0], 0)  # drop "void" ON the nested "int"
	assert_eq(out.size(), 1)
	assert_eq(ReturnTypeLayout.group_items(out[0]), ["int", "void"] as Array)


func test_move_leaves_reorders_within_group() -> void:
	var layout: Array = [ReturnTypeLayout.make_group("G", ["a", "b", "c"])]
	var out := ReturnTypeLayout.move_leaves(layout, [[0, 2]], [0, 0], -1)  # "c" before "a"
	assert_eq(ReturnTypeLayout.group_items(out[0]), ["c", "a", "b"] as Array)


func test_move_leaves_ignores_group_sources() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["int"])]
	# from_paths points at the group itself (size 1, Dictionary) — not a leaf, so no-op.
	assert_eq(ReturnTypeLayout.move_leaves(layout, [[1]], [0], 1), layout)


# --- move_group (drag & drop) -------------------------------------------------

func test_move_group_repositions_among_top_level() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["int"]), "float"]
	var out := ReturnTypeLayout.move_group(layout, 1, [2], 1)  # move "G" after "float"
	assert_eq(out[0], "void")
	assert_eq(out[1], "float")
	assert_eq(ReturnTypeLayout.group_name(out[2]), "G")


func test_move_group_noop_when_target_inside_a_group() -> void:
	var layout: Array = [ReturnTypeLayout.make_group("A", ["int"]), ReturnTypeLayout.make_group("B", ["float"])]
	assert_eq(ReturnTypeLayout.move_group(layout, 0, [1, 0], 0), layout)


func test_move_group_noop_when_dropped_on_itself() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("G", ["int"])]
	assert_eq(ReturnTypeLayout.move_group(layout, 1, [1], 0), layout)
