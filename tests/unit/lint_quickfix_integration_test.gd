extends "res://tests/framework/test_case.gd"
## Interaction: GdLinter <-> QuickFix. For each rule that has an auto-fix, assert the linter flags
## the line, the fix rewrites it, and re-linting the result is clean. This guards against the lint
## rules and their fixers drifting apart (a fix that doesn't actually resolve what was flagged).


func _assert_fix_clears(original: String, fixed: String) -> void:
	assert_size(GdLinter.lint(original), 1, "expected exactly one lint on: " + original)
	assert_empty(GdLinter.lint(fixed), "fixed line should lint clean: " + fixed)


func test_untyped_declaration_fix_clears_lint() -> void:
	var fixed := QuickFix.to_inferred_assign("var x = 1")
	assert_eq(fixed, "var x := 1")
	_assert_fix_clears("var x = 1", fixed)


func test_signal_by_name_fix_clears_lint() -> void:
	var fixed := QuickFix.fix_line("connect(\"p\", cb)")
	assert_eq(fixed, "p.connect(cb)")
	_assert_fix_clears("connect(\"p\", cb)", fixed)


func test_dict_string_key_fix_clears_lint() -> void:
	var fixed := QuickFix.fix_line("node[\"k\"] = 1")
	assert_eq(fixed, "node[&\"k\"] = 1")  # the & breaks the string-key rule
	_assert_fix_clears("node[\"k\"] = 1", fixed)


func test_name_argument_fix_clears_lint() -> void:
	var fixed := QuickFix.fix_line("add_to_group(\"e\")")
	assert_eq(fixed, "add_to_group(&\"e\")")
	_assert_fix_clears("add_to_group(\"e\")", fixed)
