extends "res://tests/framework/test_case.gd"
## Covers StrenumArgLint — flags a call argument that references the wrong string-enum (or a
## non-member) for a strenum-bound parameter. Binding comes from a CompletionEngine seeded with two
## folder-based strenums (Quality / Speed, standalone class_name files under strenum/).

var _engine: CompletionEngine


func before_test() -> void:
	_engine = CompletionEngine.new()
	_engine.set_project("res://proj")
	var quality := "class_name Quality\nconst Rare: StringName = &\"quality_rare\"\nconst Epic: StringName = &\"quality_epic\""
	var speed := "class_name Speed\nconst Fast: StringName = &\"speed_fast\""
	_engine.refresh_file("res://proj/strenum/quality.gd", quality)
	_engine.refresh_file("res://proj/strenum/speed.gd", speed)
	_engine.set_text_provider(func(p: String) -> String:
		if p.ends_with("quality.gd"): return quality
		if p.ends_with("speed.gd"): return speed
		return "")


func test_correct_strenum_argument_is_clean() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Quality.Rare)"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_wrong_strenum_is_flagged() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Speed.Fast)"
	var diags := StrenumArgLint.check(doc, _engine)
	assert_size(diags, 1)
	assert_eq(diags[0].line, 3)
	assert_contains(diags[0].message, "Quality")  # names the expected enum


func test_non_member_of_right_enum_is_flagged() -> void:
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Quality.Bogus)"
	var diags := StrenumArgLint.check(doc, _engine)
	assert_size(diags, 1)
	assert_contains(diags[0].message, "not a member")


func test_plain_member_chain_argument_is_ignored() -> void:
	# A non-strenum dotted reference in the argument must not be flagged (no false positives).
	var doc := "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tvar v := self\n\tapply(v.name)"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_strenum_reference_outside_a_call_is_ignored() -> void:
	var doc := "func use():\n\tvar q := Speed.Fast"
	assert_empty(StrenumArgLint.check(doc, _engine))


func test_null_engine_yields_nothing() -> void:
	assert_empty(StrenumArgLint.check("apply(Speed.Fast)", null))
