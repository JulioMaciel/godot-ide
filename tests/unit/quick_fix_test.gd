extends "res://tests/framework/test_case.gd"
## Covers QuickFix — the pure safe auto-fixes: signal-by-name -> direct form, string literal ->
## StringName (insert `&`), and untyped decl -> inferred (`=` -> `:=`).


func test_stringname_fix_dict_key() -> void:
	assert_eq(QuickFix.stringname_fix("node[\"k\"] = 1"), "node[&\"k\"] = 1")


func test_stringname_fix_name_argument() -> void:
	assert_eq(QuickFix.stringname_fix("add_to_group(\"e\")"), "add_to_group(&\"e\")")


func test_signal_fix_delegates_to_direct_form() -> void:
	assert_eq(QuickFix.signal_fix("connect(\"p\", cb)"), "p.connect(cb)")


func test_fix_line_prioritizes_signal_over_stringname() -> void:
	assert_eq(QuickFix.fix_line("connect(\"p\", cb)"), "p.connect(cb)")


func test_to_inferred_assign() -> void:
	assert_eq(QuickFix.to_inferred_assign("var x = 1"), "var x := 1")
	assert_eq(QuickFix.to_inferred_assign("var x: int = 1"), "")  # already typed


func test_has_fix() -> void:
	assert_true(QuickFix.has_fix("node[\"k\"] = 1"))
	assert_false(QuickFix.has_fix("var x: int = 0"))


func test_quick_fix_option_holds_label_and_callable() -> void:
	var called := func() -> void: pass
	var opt := QuickFixOption.new("Do it", called)
	assert_eq(opt.label, "Do it")
	assert_true(opt.apply.is_valid())
