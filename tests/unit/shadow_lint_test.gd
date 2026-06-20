extends "res://tests/framework/test_case.gd"
## Covers ShadowLint.check — flags declarations whose name shadows a Godot base-class member or a
## global identifier as ERRORs (the GDScript compiler only warns, and not even headless).


func test_flags_var_shadowing_base_member() -> void:
	# `name` and `position` are Node2D members (via the extends chain) — both shadow.
	var diags := ShadowLint.check("extends Node2D\nvar name: String\nvar position: Vector2")
	assert_size(diags, 2)
	for diag in diags:
		assert_true(diag.is_error())
	assert_contains(diags[0].message, "shadows")
	assert_eq(diags[0].line, 1)
	assert_eq(diags[1].line, 2)


func test_does_not_flag_non_member_name() -> void:
	# `velocity` is not a Node2D member nor a global — a clean, unshadowed name.
	assert_empty(ShadowLint.check("extends Node2D\nvar velocity: Vector2"))


func test_flags_global_function_shadow() -> void:
	# `min` is a @GlobalScope function — shadowing it is SHADOWED_GLOBAL_IDENTIFIER.
	var diags := ShadowLint.check("extends RefCounted\nvar min: int = 0")
	assert_size(diags, 1)
	assert_contains(diags[0].message, "built-in Godot name")


func test_flags_function_parameter_shadow() -> void:
	# A parameter named `name` shadows the base Node member.
	var diags := ShadowLint.check("extends Node\nfunc setup(name: String, count: int) -> void:\n\tpass")
	assert_size(diags, 1)
	assert_eq(diags[0].line, 1)
	assert_contains(diags[0].message, "name")


func test_param_default_with_comma_does_not_oversplit() -> void:
	# The comma inside `Vector2(1, 2)` must not be read as a parameter separator.
	var diags := ShadowLint.check("extends Node2D\nfunc go(origin := Vector2(1, 2)) -> void:\n\tpass")
	assert_empty(diags)


func test_flags_for_loop_variable_shadow() -> void:
	# A `for` loop variable named `owner` shadows the Node member.
	var diags := ShadowLint.check("extends Node\nfunc f() -> void:\n\tfor owner in []:\n\t\tpass")
	assert_size(diags, 1)
	assert_eq(diags[0].line, 2)


func test_no_extends_defaults_to_refcounted() -> void:
	# Without `extends`, the script derives from RefCounted; `name` is not a RefCounted member.
	assert_empty(ShadowLint.check("var name: String"))


func test_ignores_comment_and_string() -> void:
	# A shadowing name living in a comment or string interior must not fire.
	assert_empty(ShadowLint.check("extends Node\n# var name: String\nvar s := \"var name\""))
