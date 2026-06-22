extends "res://tests/framework/test_case.gd"
## Covers OverrideMethodSource.specs — building typed `func` override stubs from a virtual-method
## table, skipping already-defined methods, and seeding a return default for typed virtuals.


func test_specs_builds_typed_void_stubs() -> void:
	var virtuals := [
		{name = "_ready", args = [], return_type = ""},
		{name = "_process", args = [{name = "delta", type = "float"}], return_type = ""},
	]
	var specs := OverrideMethodSource.specs(virtuals, PackedStringArray())
	assert_size(specs, 2)
	assert_eq(specs[0]["name"], "_ready")
	assert_eq(specs[0]["insert_text"], "func _ready() -> void:\n\tpass")
	assert_eq(specs[1]["insert_text"], "func _process(delta: float) -> void:\n\tpass")


func test_specs_seeds_return_default_for_typed_virtual() -> void:
	# A non-void virtual gets a `return <default>` body (bool → false); a Variant arg (type "") is
	# emitted untyped.
	var virtuals := [{name = "_can_drop_data",
		args = [{name = "at", type = "Vector2"}, {name = "data", type = ""}], return_type = "bool"}]
	var specs := OverrideMethodSource.specs(virtuals, PackedStringArray())
	assert_eq(specs[0]["insert_text"], "func _can_drop_data(at: Vector2, data) -> bool:\n\treturn false")


func test_specs_skips_already_defined_methods() -> void:
	var virtuals := [
		{name = "_ready", args = [], return_type = ""},
		{name = "_process", args = [], return_type = ""},
	]
	var specs := OverrideMethodSource.specs(virtuals, PackedStringArray(["_ready"]))
	assert_size(specs, 1)
	assert_eq(specs[0]["name"], "_process")


func test_specs_falls_back_to_positional_arg_name_when_empty() -> void:
	var virtuals := [{name = "_foo", args = [{name = "", type = "int"}], return_type = ""}]
	var specs := OverrideMethodSource.specs(virtuals, PackedStringArray())
	assert_eq(specs[0]["insert_text"], "func _foo(arg0: int) -> void:\n\tpass")
