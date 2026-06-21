extends "res://tests/framework/test_case.gd"
## Covers StrenumArgLint — flags a call argument that references the wrong string-enum (or a
## non-member) for a strenum-bound parameter. Binding comes from a CompletionEngine seeded with an
## inner-class strenum holder (Enums.Quality / Enums.Speed).

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()
	var enums := "class_name Enums\n\nclass Quality:\n\tconst Rare: StringName = &\"quality_rare\"\n\tconst Epic: StringName = &\"quality_epic\"\n\nclass Speed:\n\tconst Fast: StringName = &\"speed_fast\""
	_engine.refresh_file("res://enums.gd", enums)
	_engine.set_text_provider(func(p: String) -> String: return enums if p == "res://enums.gd" else "")


func test_correct_strenum_argument_is_clean() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Enums.Quality.Rare)"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_wrong_strenum_is_flagged() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Enums.Speed.Fast)"
	var diags := StrenumArgLint.check(doc, _engine)
	assert_size(diags, 1)
	assert_eq(diags[0].line, 3)
	assert_contains(diags[0].message, "Enums.Quality")  # names the expected enum


func test_non_member_of_right_enum_is_flagged() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Enums.Quality.Bogus)"
	var diags := StrenumArgLint.check(doc, _engine)
	assert_size(diags, 1)
	assert_contains(diags[0].message, "not a member")


func test_plain_member_chain_argument_is_ignored() -> void:
	# A non-strenum dotted reference in the argument must not be flagged (no false positives).
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tvar v := self\n\tapply(v.name)"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_strenum_reference_outside_a_call_is_ignored() -> void:
	var doc := "func use():\n\tvar q := Enums.Speed.Fast"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_null_engine_yields_nothing() -> void:
	assert_empty(StrenumArgLint.check("apply(Enums.Speed.Fast)", null))
