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

	# void leads the list.
	assert_eq(opts[0]["label"], "void")
	assert_eq(opts[0]["type"], "void")
	assert_eq(opts[0]["default"], "")

	var int_opt := _find(opts, "int")
	assert_eq(int_opt["type"], "int")
	assert_eq(int_opt["default"], "0")

	assert_eq(_find(opts, "StringName")["default"], "&\"\"")

	# Variant is excluded — the feature forces concrete types.
	assert_empty(_find(opts, "Variant"))

	# Current-file enum → first-member default.
	var mood := _find(opts, "Mood")
	assert_eq(mood["type"], "Mood")
	assert_eq(mood["default"], "Mood.HAPPY")

	# Plain project class → null default.
	assert_eq(_find(opts, "Player")["default"], "null")

	# Strenum holder → listed as StringName, not as a plain class.
	var quality := _find(opts, "Quality")
	assert_eq(quality["type"], "StringName")
	assert_eq(quality["default"], "&\"\"")

	# Inner (qualified) strenum likewise maps to StringName.
	assert_eq(_find(opts, "Enums.Rarity")["type"], "StringName")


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


func _find(opts: Array[Dictionary], label: String) -> Dictionary:
	for opt in opts:
		if opt["label"] == label:
			return opt
	return {}
