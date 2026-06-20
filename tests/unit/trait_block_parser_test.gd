extends "res://tests/framework/test_case.gd"
## Covers TraitBlockParser — scans `#region @trait ...` blocks, distinguishing a definition
## (no source) from a mirror (`(from res://path.gd)`), with correct spans and bodies.


func test_parses_definition_block() -> void:
	var text := "#region @trait Damageable\nfunc take_damage(amount: int) -> void:\n\tpass\n#endregion"
	var blocks := TraitBlockParser.parse(text)
	assert_size(blocks, 1)
	var b := blocks[0]
	assert_eq(b.trait_name, "Damageable")
	assert_false(b.is_mirror())
	assert_contains(b.body, "func take_damage")
	assert_eq(b.start_line, 0)
	assert_eq(b.end_line, 3)


func test_parses_mirror_block_with_source() -> void:
	var text := "#region @trait Damageable (from res://traits/damageable.gd)\n\tpass\n#endregion"
	var mirrors := TraitBlockParser.mirrors(text)
	assert_size(mirrors, 1)
	assert_true(mirrors[0].is_mirror())
	assert_eq(mirrors[0].source_path, "res://traits/damageable.gd")


func test_definitions_and_mirrors_are_partitioned() -> void:
	var text := "#region @trait A\n\tpass\n#endregion\n#region @trait B (from res://b.gd)\n\tpass\n#endregion"
	assert_size(TraitBlockParser.definitions(text), 1)
	assert_size(TraitBlockParser.mirrors(text), 1)
	assert_eq(TraitBlockParser.definitions(text)[0].trait_name, "A")


func test_unterminated_region_yields_no_block() -> void:
	assert_empty(TraitBlockParser.parse("#region @trait A\nfunc x():\n\tpass"))
