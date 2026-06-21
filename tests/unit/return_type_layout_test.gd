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
