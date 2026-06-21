extends "res://tests/framework/test_case.gd"
## Covers ReturnTypeCatalog.options — the curated, ordered return-type list for the right-click picker:
## void first, builtins (no Variant), current-file enums, project classes, then strenums (typed as
## StringName but keeping their own label). Strenum holders are not double-listed as plain classes.


func test_options_order_and_contents() -> void:
	var enum_members := {"Mood": PackedStringArray(["HAPPY", "SAD"])}
	var classes := PackedStringArray(["Player", "Quality"])
	var top := PackedStringArray(["Quality"])
	var inner := PackedStringArray(["Enums.Rarity"])
	var opts := ReturnTypeCatalog.options(enum_members, classes, top, inner)

	# void leads the list (coloured as a builtin type, like the editor).
	assert_eq(opts[0]["label"], "void")
	assert_eq(opts[0]["type"], "void")
	assert_eq(opts[0]["default"], "")
	assert_eq(opts[0]["kind"], ReturnTypeCatalog.Kind.BUILTIN)

	var int_opt := _find(opts, "int")
	assert_eq(int_opt["type"], "int")
	assert_eq(int_opt["default"], "0")
	assert_eq(int_opt["kind"], ReturnTypeCatalog.Kind.BUILTIN)

	assert_eq(_find(opts, "StringName")["default"], "&\"\"")

	# Variant is excluded — the feature forces concrete types.
	assert_empty(_find(opts, "Variant"))

	# Current-file enum → first-member default, enum colour.
	var mood := _find(opts, "Mood")
	assert_eq(mood["type"], "Mood")
	assert_eq(mood["default"], "Mood.HAPPY")
	assert_eq(mood["kind"], ReturnTypeCatalog.Kind.ENUM)

	# Plain project class → null default, class colour.
	var player := _find(opts, "Player")
	assert_eq(player["default"], "null")
	assert_eq(player["kind"], ReturnTypeCatalog.Kind.CLASS)

	# Strenum holder → listed as StringName, not as a plain class; strenum colour.
	var quality := _find(opts, "Quality")
	assert_eq(quality["type"], "StringName")
	assert_eq(quality["default"], "&\"\"")
	assert_eq(quality["kind"], ReturnTypeCatalog.Kind.STRENUM)

	# Inner (qualified) strenum likewise maps to StringName.
	assert_eq(_find(opts, "Enums.Rarity")["type"], "StringName")
	assert_eq(_find(opts, "Enums.Rarity")["kind"], ReturnTypeCatalog.Kind.STRENUM)


func test_enum_without_members_defaults_to_zero() -> void:
	var opts := ReturnTypeCatalog.options(
		{"Empty": PackedStringArray()}, PackedStringArray(), PackedStringArray(), PackedStringArray())
	assert_eq(_find(opts, "Empty")["default"], "0")


func test_no_duplicate_labels() -> void:
	# "Quality" appears in both classes and top-strenums; it should surface once (as a strenum).
	var opts := ReturnTypeCatalog.options(
		{}, PackedStringArray(["Quality"]), PackedStringArray(["Quality"]), PackedStringArray())
	var count := 0
	for opt in opts:
		if opt["label"] == "Quality":
			count += 1
	assert_eq(count, 1)
	assert_eq(_find(opts, "Quality")["type"], "StringName")


func test_build_with_group_yields_submenu() -> void:
	var layout: Array = ["void", ReturnTypeLayout.make_group("Vectors", ["Vector2", "Vector3"]), "@strenums"]
	var tree := ReturnTypeCatalog.build(layout, {}, PackedStringArray(),
		PackedStringArray(["Quality"]), PackedStringArray())
	assert_eq(tree[0]["label"], "void")                       # leaf first
	assert_eq(tree[1]["group"], "Vectors")                    # group entry
	assert_eq(tree[1]["items"].size(), 2)
	assert_eq(tree[1]["items"][0]["label"], "Vector2")
	assert_eq(tree[1]["items"][0]["kind"], ReturnTypeCatalog.Kind.BUILTIN)
	assert_eq(tree[2]["label"], "Quality")                    # @strenums expanded after the group
	assert_eq(tree[2]["type"], "StringName")


func test_build_drops_empty_group_and_placeholder() -> void:
	# An empty group and a placeholder with no live items contribute nothing.
	var layout: Array = ["void", ReturnTypeLayout.make_group("Empty", []), "@classes"]
	var tree := ReturnTypeCatalog.build(layout, {}, PackedStringArray(), PackedStringArray(), PackedStringArray())
	assert_eq(tree.size(), 1)
	assert_eq(tree[0]["label"], "void")


func test_build_honours_custom_order() -> void:
	var tree := ReturnTypeCatalog.build(["bool", "int"], {}, PackedStringArray(),
		PackedStringArray(), PackedStringArray())
	assert_eq(tree[0]["label"], "bool")
	assert_eq(tree[1]["label"], "int")
	assert_eq(tree.size(), 2)


func _find(opts: Array[Dictionary], label: String) -> Dictionary:
	for opt in opts:
		if opt["label"] == label:
			return opt
	return {}
