extends "res://tests/framework/test_case.gd"
## Covers GdLinter.lint — the in-process style lints enforcing this project's documented
## rules (the GDScript compiler does NOT flag these). Each input below targets one rule.


func test_clean_code_has_no_warnings() -> void:
	assert_empty(GdLinter.lint("var x: int = 0\nconst N: int = 1"))


func test_flags_variant_declaration() -> void:
	var diags := GdLinter.lint("var x: Variant")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "Variant")


func test_flags_get_infer() -> void:
	var diags := GdLinter.lint("var data := cfg.get(\"k\")")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "infers Variant")


func test_flags_string_literal_dict_key() -> void:
	var diags := GdLinter.lint("node[\"health\"] = 1")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "StringName key")


func test_flags_signal_call_by_name() -> void:
	var diags := GdLinter.lint("connect(\"pressed\", on_press)")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "Reference the signal directly")


func test_flags_string_name_arg() -> void:
	var diags := GdLinter.lint("add_to_group(\"enemies\")")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "group/action/theme")


func test_flags_untyped_declaration() -> void:
	var diags := GdLinter.lint("var count = 0")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "Untyped declaration")


func test_flags_missing_return_type_when_value_returned() -> void:
	var diags := GdLinter.lint("func compute():\n\treturn 5")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "return type")


func test_does_not_fire_inside_comment() -> void:
	# A rule must not fire on text that lives in a comment (masked out before linting).
	assert_empty(GdLinter.lint("# var x: Variant"))
