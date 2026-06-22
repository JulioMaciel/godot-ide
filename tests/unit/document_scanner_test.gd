extends "res://tests/framework/test_case.gd"
## Covers DocumentScanner — the regex-based single-document symbol scanner that feeds
## context-aware completion (extends base, class_name, local symbols, enums, var types).


func test_extends_base() -> void:
	assert_eq(DocumentScanner.extends_base("extends Node2D\nvar x := 1"), "Node2D")
	assert_eq(DocumentScanner.extends_base("var x := 1"), "")


func test_declared_class_name() -> void:
	assert_eq(DocumentScanner.declared_class_name("class_name Foo\nextends Node"), "Foo")
	assert_eq(DocumentScanner.declared_class_name("extends Node"), "")


func test_local_symbols_collects_each_kind() -> void:
	var text := "func do_thing():\n\tpass\nvar health: int\nconst MAX = 5\nsignal died\nenum State { A, B }"
	var names := PackedStringArray()
	for item in DocumentScanner.local_symbols(text):
		names.append(item.text)
	assert_has_all(names, ["do_thing", "health", "MAX", "died", "State"])


func test_enum_values() -> void:
	var values := DocumentScanner.enum_values("enum State { IDLE, RUN, JUMP }")
	assert_eq(values["State"], ["IDLE", "RUN", "JUMP"])


func test_var_type_explicit_and_inferred() -> void:
	assert_eq(DocumentScanner.var_type("var hp: int = 5", "hp"), "int")
	assert_eq(DocumentScanner.var_type("var v := Vector2()", "v"), "Vector2")
	assert_eq(DocumentScanner.var_type("var n := Node2D.new()", "n"), "Node2D")


func test_member_at_line() -> void:
	assert_eq(DocumentScanner.member_at_line("func foo():"), "foo")
	assert_eq(DocumentScanner.member_at_line("\tx += 1"), "")


func test_is_string_enum_holder() -> void:
	var holder := "class_name Direction\nconst north: StringName = &\"direction_north\"\nconst all: Array[StringName] = [north]"
	assert_true(DocumentScanner.is_string_enum_holder(holder))
	assert_false(DocumentScanner.is_string_enum_holder("class_name Plain\nvar x := 1"))


func test_inner_classes_and_strenum_detection() -> void:
	var text := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\"\n\nclass Helper:\n\tvar x := 1"
	assert_has_all(DocumentScanner.inner_classes(text), ["Quality", "Helper"])
	assert_eq(DocumentScanner.inner_strenum_classes(text), ["Quality"])  # Helper has no StringName const


func test_inner_class_members() -> void:
	var text := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\""
	var names := PackedStringArray()
	for item in DocumentScanner.inner_class_members(text, "Quality"):
		names.append(item.text)
	assert_eq(names, ["Rare", "Epic"])


func test_top_level_symbols_excludes_inner_members() -> void:
	var text := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\nvar top_field := 1"
	var names := PackedStringArray()
	for item in DocumentScanner.top_level_symbols(text):
		names.append(item.text)
	assert_has_all(names, ["Quality", "top_field"])
	assert_false("Rare" in names)  # inner member, reached via Enums.Quality.Rare — not a direct member


func test_inner_const_all_not_top_level_holder() -> void:
	# An indented inner-class `const all` must NOT mark the container as a top-level string-enum holder.
	var text := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst all: Array[StringName] = [Rare]"
	assert_false(DocumentScanner.is_string_enum_holder(text))


func test_func_params_parses_names_and_types() -> void:
	var text := "func apply(quality: StringName, count := 3, items: Array[int]) -> void:\n\tpass"
	var params := DocumentScanner.func_params(text, "apply")
	assert_size(params, 3)
	assert_eq(params[0].name, "quality")
	assert_eq(params[0].type, "StringName")
	assert_eq(params[1].name, "count")
	assert_eq(params[1].type, "")               # `count := 3` is untyped
	assert_eq(params[2].name, "items")
	assert_eq(params[2].type, "Array")          # outer type captured, `[int]` dropped


func test_func_params_absent_func_is_empty() -> void:
	assert_empty(DocumentScanner.func_params("func other():\n\tpass", "apply"))


func test_has_func_distinguishes_missing_from_no_params() -> void:
	var text := "func ready():\n\tpass\nfunc other():\n\tpass"
	assert_true(DocumentScanner.has_func(text, "ready"))    # exists, zero params
	assert_false(DocumentScanner.has_func(text, "missing"))


func test_func_return_type() -> void:
	var text := "func a() -> Vector2:\n\tpass\nfunc b():\n\tpass"
	assert_eq(DocumentScanner.func_return_type(text, "a"), "Vector2")
	assert_eq(DocumentScanner.func_return_type(text, "b"), "")   # untyped return


func test_strenum_hint_reads_doccomment() -> void:
	var text := "## @strenum mode: Enums.Quality\nfunc apply(mode: StringName) -> void:\n\tpass"
	assert_eq(DocumentScanner.strenum_hint(text, "apply", "mode"), "Enums.Quality")
	assert_eq(DocumentScanner.strenum_hint(text, "apply", "other"), "")  # param not hinted


func test_strenum_hint_return_form() -> void:
	# `## @strenum -> Enum` binds the return value (param name "->").
	var text := "## @strenum -> Enums.Quality\nfunc pick() -> StringName:\n\treturn Enums.Quality.Rare"
	assert_eq(DocumentScanner.strenum_hint(text, "pick", "->"), "Enums.Quality")


func test_inner_member_line_scoped_to_inner_class() -> void:
	# Both inner classes declare `Rare`; each must resolve to its own line.
	var text := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\nclass Speed:\n\tconst Rare: StringName = &\"speed_rare\""
	assert_eq(DocumentScanner.inner_member_line(text, "Quality", "Rare"), 3)
	assert_eq(DocumentScanner.inner_member_line(text, "Speed", "Rare"), 6)
	assert_eq(DocumentScanner.inner_member_line(text, "Quality", "Nope"), -1)
