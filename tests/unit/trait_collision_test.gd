extends "res://tests/framework/test_case.gd"
## Covers TraitCollision.check — flags a trait-mirror member whose name also exists in the host's
## own members (a duplicate the compiler would reject on save).


func test_flags_member_colliding_with_host_own() -> void:
	var text := "var health: int\n#region @trait Vitals (from res://v.gd)\nvar health: int\n#endregion"
	var diags := TraitCollision.check(text)
	assert_size(diags, 1)
	assert_eq(diags[0].line, 2)
	assert_eq(diags[0].severity, Diagnostic.Severity.WARNING)
	assert_contains(diags[0].message, "collides")


func test_no_collision_when_names_differ() -> void:
	var text := "var hp: int\n#region @trait Vitals (from res://v.gd)\nvar mana: int\n#endregion"
	assert_empty(TraitCollision.check(text))


func test_no_blocks_means_no_diagnostics() -> void:
	assert_empty(TraitCollision.check("var x := 1\nfunc y():\n\tpass"))
