extends "res://tests/framework/test_case.gd"
## Covers TraitMirror — builds the read-only mirror block and recognizes the `#t` import line
## (without misfiring on ordinary `#`-comments).


func test_block_text_format() -> void:
	var out := TraitMirror.block_text("Damageable", "func hurt():\n\tpass", "res://d.gd")
	assert_eq(out, "#region @trait Damageable (from res://d.gd)\nfunc hurt():\n\tpass\n#endregion")


func test_is_import_line() -> void:
	assert_true(TraitMirror.is_import_line("#t"))
	assert_true(TraitMirror.is_import_line("#t Dam"))
	assert_true(TraitMirror.is_import_line("\t#t "))
	# Not imports: ordinary comments, multi-word.
	assert_false(TraitMirror.is_import_line("#todo"))
	assert_false(TraitMirror.is_import_line("#t foo bar"))


func test_import_partial() -> void:
	assert_eq(TraitMirror.import_partial("#t Dam"), "Dam")
	assert_eq(TraitMirror.import_partial("#t"), "")
