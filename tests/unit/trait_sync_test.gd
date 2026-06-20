extends "res://tests/framework/test_case.gd"
## Covers TraitSync.apply — rewrites a document's mirror blocks to the current canonical body
## and source, leaving unknown-trait mirrors and mirror-free documents untouched.


func test_resyncs_stale_mirror_body_and_source() -> void:
	var text := "#region @trait Damageable (from res://old.gd)\nold body\n#endregion"
	var bodies: Dictionary[String, String] = {"Damageable": "new body"}
	var sources: Dictionary[String, String] = {"Damageable": "res://new.gd"}
	assert_eq(TraitSync.apply(text, bodies, sources),
		"#region @trait Damageable (from res://new.gd)\nnew body\n#endregion")


func test_unknown_trait_mirror_is_left_untouched() -> void:
	var text := "#region @trait Ghost (from res://ghost.gd)\nbody\n#endregion"
	var bodies: Dictionary[String, String] = {"Other": "x"}
	var sources: Dictionary[String, String] = {}
	assert_eq(TraitSync.apply(text, bodies, sources), text)


func test_document_without_mirrors_unchanged() -> void:
	var text := "extends Node\nvar x := 1"
	var bodies: Dictionary[String, String] = {"Damageable": "new"}
	var sources: Dictionary[String, String] = {}
	assert_eq(TraitSync.apply(text, bodies, sources), text)
