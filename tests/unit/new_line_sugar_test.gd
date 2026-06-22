extends "res://tests/framework/test_case.gd"
## Covers NewLineSugar.expand — a fresh-line prefix expands to the predicted keyword with a
## caret offset, or {} for a non-trigger.


func test_expands_known_prefixes() -> void:
	var v := NewLineSugar.expand("v")
	assert_eq(v["text"], "var ")
	assert_eq(v["caret"], 4)

	var f := NewLineSugar.expand("f")
	assert_eq(f["text"], "func () -> void:")  # return type forced to void by default
	assert_eq(f["caret"], 5)  # caret before "(" to type the name

	var iff := NewLineSugar.expand("if")
	assert_eq(iff["text"], "if :")
	assert_eq(iff["caret"], 3)


func test_unknown_prefix_returns_empty() -> void:
	assert_empty(NewLineSugar.expand("xyz"))
	assert_empty(NewLineSugar.expand(""))


func test_ret_seeds_typed_default_inside_function() -> void:
	# `ret` on a line one tab deep, inside a `-> int` func, expands to `return 0`.
	var above := "func score() -> int:"
	var r := NewLineSugar.ret_with_default(above, 1)
	assert_eq(r["text"], "return 0")
	assert_eq(r["caret"], 8)  # caret at end, over the seeded default

	var f := NewLineSugar.ret_with_default("func make() -> Vector2:", 1)
	assert_eq(f["text"], "return Vector2()")

	var obj := NewLineSugar.ret_with_default("func node() -> Node:", 1)
	assert_eq(obj["text"], "return null")


func test_ret_climbs_past_control_blocks_to_enclosing_func() -> void:
	var above := "func score() -> int:\n\tif ready:"
	var r := NewLineSugar.ret_with_default(above, 2)  # `ret` is two tabs deep, inside the `if`
	assert_eq(r["text"], "return 0")


func test_ret_falls_back_for_void_or_untyped_func() -> void:
	assert_empty(NewLineSugar.ret_with_default("func setup() -> void:", 1))  # explicit void
	assert_empty(NewLineSugar.ret_with_default("func setup():", 1))          # untyped
	assert_empty(NewLineSugar.ret_with_default("", 1))                       # no enclosing func


func test_ret_uses_nearest_func_not_an_earlier_typed_one() -> void:
	# An earlier `-> int` func must not leak into a later untyped func's body.
	var above := "func a() -> int:\n\tpass\nfunc b():"
	assert_empty(NewLineSugar.ret_with_default(above, 1))
