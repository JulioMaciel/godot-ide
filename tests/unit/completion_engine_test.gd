extends "res://tests/framework/test_case.gd"
## Covers CompletionEngine — the in-process completion orchestrator. Focused on stable,
## ClassDB-independent behavior: type-position completion, global symbols, identifier lookup,
## token classification, and type inference.

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()


func _texts(items: Array[CompletionItem]) -> PackedStringArray:
	var names := PackedStringArray()
	for item in items:
		names.append(item.text)
	return names


func _find(items: Array[CompletionItem], text: String) -> CompletionItem:
	for item in items:
		if item.text == text:
			return item
	return null


func _override_texts(items: Array[CompletionItem]) -> PackedStringArray:
	var out := PackedStringArray()
	for item in items:
		if item.detail == CompletionItem.DETAIL_OVERRIDE:
			out.append(item.text)
	return out


func _postfix_texts(items: Array[CompletionItem]) -> PackedStringArray:
	var out := PackedStringArray()
	for item in items:
		if item.detail == CompletionItem.DETAIL_POSTFIX:
			out.append(item.text)
	return out


func test_type_position_offers_builtin_types() -> void:
	# Caret right after `var x: ` -> only types are valid here.
	assert_has_all(_texts(_engine.complete("var x: ", 0, 7)), ["int", "Vector2"])


func test_global_position_includes_local_symbols() -> void:
	var names := _texts(_engine.complete("func helper():\n\tpass\nh", 2, 1))
	assert_has(names, "helper")


func test_symbol_at_returns_identifier_under_caret() -> void:
	assert_eq(_engine.symbol_at("var health := 1", 0, 6), "health")


func test_class_name_at_path_reflects_indexed_file() -> void:
	_engine.refresh_file("res://creature.gd", "class_name Creature\nextends Node")
	assert_eq(_engine.class_name_at_path("res://creature.gd"), "Creature")
	assert_eq(_engine.class_name_at_path("res://plain.gd"), "")  # no class_name
	assert_false(_engine.is_strenum_path("res://creature.gd"))


func test_is_strenum_path_for_holder() -> void:
	_engine.refresh_file("res://dir.gd", "class_name Direction\nconst all: Array[StringName] = [north]")
	assert_true(_engine.is_strenum_path("res://dir.gd"))


func test_classify_token_numeric_vs_builtin() -> void:
	var empty := PackedStringArray()
	assert_eq(_engine.classify_token("int", 0, 0, empty)["category"], CompletionEngine.TokenCategory.NUMERIC_TYPE)
	assert_eq(_engine.classify_token("Vector2", 0, 0, empty)["category"], CompletionEngine.TokenCategory.BUILTIN_TYPE)


func test_enum_key_names_for_global_strenum_holder() -> void:
	var src := "class_name Direction\nconst north: StringName = &\"direction_north\"\nconst south: StringName = &\"direction_south\"\nconst all: Array[StringName] = [north, south]"
	_engine.refresh_file("res://direction.gd", src)
	_engine.set_text_provider(func(p: String) -> String: return src if p == "res://direction.gd" else "")
	var names := _engine.enum_key_names("", "Direction")
	assert_has_all(names, ["Direction.north", "Direction.south"])
	assert_false("Direction.all" in names)  # the `all` helper array is not a key


func test_enum_key_names_for_native_enum_in_project_file() -> void:
	var src := "class_name GE\nenum DMG { FIRE, ICE, POISON }"
	_engine.refresh_file("res://ge.gd", src)
	_engine.set_text_provider(func(p: String) -> String: return src if p == "res://ge.gd" else "")
	var names := _engine.enum_key_names("", "GE.DMG")
	assert_has_all(names, ["GE.DMG.FIRE", "GE.DMG.ICE", "GE.DMG.POISON"])


func test_enum_key_names_empty_for_non_enum_type() -> void:
	assert_empty(_engine.enum_key_names("", "float"))


func test_completion_at_scaffolded_dict_key_prefix_lists_members() -> void:
	# The Enter-scaffold inserts an indented `GE.DMG.` line; completion there must list the enum leaves.
	var src := "class_name GE\nenum DMG { FIRE, ICE, POISON }"
	_engine.refresh_file("res://ge.gd", src)
	_engine.set_text_provider(func(p: String) -> String: return src if p == "res://ge.gd" else "")
	var doc := "var resistances: Dictionary[GE.DMG, float] = {\n\tGE.DMG.\n}"
	var names := _texts(_engine.complete(doc, 1, 8))  # caret right after `\tGE.DMG.`
	assert_has_all(names, ["FIRE", "ICE", "POISON"])


func test_await_bare_offers_signals_and_timer_first() -> void:
	# A bare `await ` operand surfaces this script's signals plus the create_timer().timeout idiom.
	var doc := "signal hit\nvar speed := 5\nawait "
	var names := _texts(_engine.complete(doc, 2, 6))
	assert_has(names, "hit")
	assert_has(names, "get_tree().create_timer(0.0).timeout")
	# Globals still follow so `await some_coroutine()` stays reachable.
	assert_has(names, "speed")


func test_await_receiver_chain_constrains_to_signals() -> void:
	# `await self.` lists only signals (you await a signal, not a property).
	var doc := "signal hit\nvar speed := 5\nawait self."
	var names := _texts(_engine.complete(doc, 2, 11))
	assert_has(names, "hit")
	assert_false("speed" in names)


func test_override_completion_offers_engine_virtuals_at_class_body() -> void:
	# A bare partial at class-body declaration context offers overridable engine hooks as full stubs.
	var doc := "extends Node\n_re"
	var items := _engine.complete(doc, 1, 3)
	assert_has_all(_texts(items), ["_ready", "_process"])
	var ready := _find(items, "_ready")
	assert_not_null(ready)
	assert_eq(ready.detail, CompletionItem.DETAIL_OVERRIDE)
	assert_eq(ready.inserted_text(), "func _ready() -> void:\n\tpass")


func test_override_completion_skips_already_defined_and_non_decl_context() -> void:
	# An already-overridden `_ready` is not re-offered as a STUB (it may still appear as the doc's own
	# callable function); a mid-expression context offers no override stubs at all.
	var overrides := _override_texts(_engine.complete("extends Node\nfunc _ready() -> void:\n\tpass\n_re", 3, 3))
	assert_has(overrides, "_process")    # other virtuals still offered
	assert_false("_ready" in overrides)  # already defined → no duplicate stub
	assert_empty(_override_texts(_engine.complete("extends Node\nx = _re", 1, 7)))


func test_override_completion_respects_disable_flag() -> void:
	_engine.offer_override_completions = false
	assert_false("_ready" in _texts(_engine.complete("extends Node\n_re", 1, 3)))


func test_postfix_offered_for_statement_start_chain() -> void:
	# A statement-start chain `velocity.if` offers postfix templates (marked DETAIL_POSTFIX).
	var items := _engine.complete("velocity.if", 0, 11)
	var postfix := PackedStringArray()
	for item in items:
		if item.detail == CompletionItem.DETAIL_POSTFIX:
			postfix.append(item.text)
	assert_has_all(postfix, ["if", "for", "return"])
	var iff := _find(items, "if")
	assert_not_null(iff)
	assert_eq(iff.inserted_text(), PostfixTemplate.SENTINEL + "if")


func test_postfix_not_offered_mid_expression() -> void:
	# `x = velocity.` is not a statement-start chain — no postfix templates there.
	assert_empty(_postfix_texts(_engine.complete("x = velocity.", 0, 13)))


func test_postfix_respects_disable_flag() -> void:
	_engine.offer_postfix_completions = false
	assert_empty(_postfix_texts(_engine.complete("velocity.if", 0, 11)))


func test_infer_type_from_literals_and_constructors() -> void:
	assert_eq(_engine.infer_type("", "true"), "bool")
	assert_eq(_engine.infer_type("", "\"hi\""), "String")
	assert_eq(_engine.infer_type("", "&\"name\""), "StringName")
	assert_eq(_engine.infer_type("", "42"), "int")
	assert_eq(_engine.infer_type("", "3.14"), "float")
	assert_eq(_engine.infer_type("", "Vector2()"), "Vector2")
	assert_eq(_engine.infer_type("", "Node2D.new()"), "Node2D")


func test_rewrite_untyped_declaration() -> void:
	assert_eq(_engine.rewrite_untyped_declaration("", "var x := 5"), "var x: int = 5")
	# Already-typed declarations are not rewritten.
	assert_eq(_engine.rewrite_untyped_declaration("", "var x: int = 5"), "")


func test_inferred_decl_type_for_inlay_hint() -> void:
	# Drives the inlay hint: just the type, no rewrite.
	assert_eq(_engine.inferred_decl_type("", "var x := 5"), "int")
	assert_eq(_engine.inferred_decl_type("", "\tvar p := Vector2(1, 2)"), "Vector2")
	assert_eq(_engine.inferred_decl_type("", "const NAME := \"hi\""), "String")


func test_inferred_decl_type_empty_when_already_typed_or_ambiguous() -> void:
	assert_eq(_engine.inferred_decl_type("", "var x: int = 5"), "")   # explicit type — no hint
	assert_eq(_engine.inferred_decl_type("", "var x = a + b"), "")     # ambiguous expression
	assert_eq(_engine.inferred_decl_type("", "func foo() -> void:"), "")  # not a declaration


func test_inner_strenum_chain_completion() -> void:
	# `Enums.Quality.Rare` form: container class_name with inner `class Quality:` holding StringName consts.
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\""
	_engine.refresh_file("res://enums.gd", enums)
	_engine.set_text_provider(func(p: String) -> String: return enums if p == "res://enums.gd" else "")
	# `Enums.` lists the inner enum class.
	var top := "var q = Enums."
	assert_has(_texts(_engine.complete(top, 0, top.length())), "Quality")
	# `Enums.Quality.` lists its StringName members.
	var deep := "var q = Enums.Quality."
	assert_has_all(_texts(_engine.complete(deep, 0, deep.length())), ["Rare", "Epic"])


func test_inner_strenum_member_type_is_stringname() -> void:
	# Auto-type-by-value: `var q := Enums.Quality.Rare` infers StringName.
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\""
	_engine.refresh_file("res://enums.gd", enums)
	_engine.set_text_provider(func(p: String) -> String: return enums if p == "res://enums.gd" else "")
	assert_eq(_engine.infer_type("", "Enums.Quality.Rare"), "StringName")


func _with_enums() -> void:
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\""
	_engine.refresh_file("res://enums.gd", enums)
	_engine.set_text_provider(func(p: String) -> String: return enums if p == "res://enums.gd" else "")


func test_argument_completion_binds_strenum_by_param_name() -> void:
	_with_enums()
	# Param `quality` name-matches strenum leaf `Quality`; filling the arg offers its options.
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply("
	assert_has_all(_texts(_engine.complete(doc, 3, 7)), ["Enums.Quality.Rare", "Enums.Quality.Epic"])


func test_argument_completion_binds_strenum_by_hint() -> void:
	_with_enums()
	# Param `mode` doesn't name-match, but a `## @strenum` hint binds it.
	var doc := "## @strenum mode: Enums.Quality\nfunc apply(mode: StringName) -> void:\n\tpass\nfunc use():\n\tapply("
	assert_has(_texts(_engine.complete(doc, 4, 7)), "Enums.Quality.Rare")


func test_argument_completion_skips_non_stringname_param() -> void:
	_with_enums()
	var doc := "func apply(quality: int) -> void:\n\tpass\nfunc use():\n\tapply("
	assert_false("Enums.Quality.Rare" in _texts(_engine.complete(doc, 3, 7)))


func test_argument_completion_for_receiver_method() -> void:
	# Binding resolves through a receiver's type up to the method's project source.
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\""
	var player := "class_name Player\nextends Node\nfunc set_quality(quality: StringName) -> void:\n\tpass"
	_engine.refresh_file("res://enums.gd", enums)
	_engine.refresh_file("res://player.gd", player)
	_engine.set_text_provider(func(p: String) -> String:
		if p == "res://enums.gd": return enums
		if p == "res://player.gd": return player
		return "")
	var doc := "func use():\n\tvar p := Player.new()\n\tp.set_quality("
	assert_has(_texts(_engine.complete(doc, 2, 15)), "Enums.Quality.Rare")


func test_argument_completion_at_second_argument() -> void:
	_with_enums()
	# arg_index 1 (after the comma) binds to the second parameter `quality`.
	var doc := "func apply(count: int, quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(1, "
	assert_has(_texts(_engine.complete(doc, 3, 10)), "Enums.Quality.Rare")


func test_locate_definition_inner_strenum_member() -> void:
	# F12 on `Rare` in `Enums.Quality.Rare` resolves to the inner const's line in the container file.
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\""
	_engine.refresh_file("res://enums.gd", enums)
	_engine.set_text_provider(func(p: String) -> String: return enums if p == "res://enums.gd" else "")
	var doc := "var q := Enums.Quality.Rare"
	var loc := _engine.locate_definition(doc, "res://doc.gd", 0, 24)  # caret on "Rare"
	assert_eq(loc.path, "res://enums.gd")
	assert_eq(loc.line, 3)


func test_strenum_highlight_names_includes_inner_leaves() -> void:
	_with_enums()
	# The inner enum leaf gets the strenum colour like a top-level holder name.
	assert_has(_engine.strenum_highlight_names(), "Quality")
