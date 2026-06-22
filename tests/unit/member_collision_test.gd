extends "res://tests/framework/test_case.gd"
## Covers MemberCollision.check — flags two members declared with the same name in the same class
## scope (the duplicate the GDScript compiler rejects) as an ERROR on the later declaration.


func test_flags_var_and_func_same_name() -> void:
	# The headline case: a `var` and a `func` both named `foo` on the same class.
	var diags := MemberCollision.check("var foo: int\nfunc foo() -> void:\n\tpass")
	assert_size(diags, 1)
	assert_true(diags[0].is_error())
	assert_eq(diags[0].line, 1)  # flagged on the second (func) declaration
	assert_contains(diags[0].message, "foo")
	assert_contains(diags[0].message, "variable")  # names the kind of the first declaration


func test_flags_only_the_later_declaration() -> void:
	# Three same-named members → two collisions (the 2nd and 3rd), not the first.
	var diags := MemberCollision.check("var a\nconst a := 1\nfunc a() -> void:\n\tpass")
	assert_size(diags, 2)
	assert_eq(diags[0].line, 1)
	assert_eq(diags[1].line, 2)


func test_distinct_names_are_clean() -> void:
	assert_empty(MemberCollision.check("var foo: int\nfunc bar() -> void:\n\tpass\nsignal baz"))


func test_signal_and_enum_collision() -> void:
	var diags := MemberCollision.check("signal ready_now\nenum ready_now { A }")
	assert_size(diags, 1)
	assert_eq(diags[0].line, 1)


func test_local_in_func_body_does_not_collide_with_member() -> void:
	# A `var foo` that is actually a local inside a func body (deeper indent) is not a class member,
	# so it must not collide with the real member `foo`.
	var diags := MemberCollision.check("var foo: int\nfunc go() -> void:\n\tvar foo := 1\n\treturn")
	assert_empty(diags)


func test_inner_class_is_its_own_scope() -> void:
	# A name reused between the outer class and an inner `class` body is fine — separate scopes.
	var src := "var value: int\nclass Inner:\n\tvar value: int\n\tvar value: int"
	var diags := MemberCollision.check(src)
	assert_size(diags, 1)        # only the genuine in-Inner duplicate
	assert_eq(diags[0].line, 3)  # the second `value` inside Inner


func test_inner_class_name_collides_with_outer_member() -> void:
	# An inner `class Foo:` and an outer `var Foo` share the outer scope — a real collision.
	var diags := MemberCollision.check("var Foo: int\nclass Foo:\n\tvar x: int")
	assert_size(diags, 1)
	assert_eq(diags[0].line, 1)


func test_ignores_comment_and_string() -> void:
	# A duplicate name living only in a comment or a string interior must not fire.
	var src := "var foo: int\n# func foo():\nvar s := \"func foo\""
	assert_empty(MemberCollision.check(src))
