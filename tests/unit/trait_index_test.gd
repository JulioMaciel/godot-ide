extends "res://tests/framework/test_case.gd"
## Covers TraitIndex — the project-wide catalog of trait definitions. Tests use update_file
## (in-memory) to avoid scanning the real project tree.

var _index: TraitIndex


func before_test() -> void:
	_index = TraitIndex.new()


func test_update_file_registers_definition() -> void:
	_index.update_file("res://v.gd", "#region @trait Vitals\nvar hp: int\n#endregion")
	assert_true(_index.has("Vitals"))
	assert_contains(_index.body_of("Vitals"), "var hp: int")
	assert_eq(_index.source_of("Vitals"), "res://v.gd")
	assert_has(_index.names(), "Vitals")


func test_update_file_drops_definitions_no_longer_present() -> void:
	_index.update_file("res://v.gd", "#region @trait Vitals\nvar hp: int\n#endregion")
	_index.update_file("res://v.gd", "extends Node\nvar x := 1")  # trait removed
	assert_false(_index.has("Vitals"))


func test_bodies_and_sources_return_copies() -> void:
	_index.update_file("res://v.gd", "#region @trait Vitals\nvar hp: int\n#endregion")
	var bodies := _index.bodies()
	bodies["Vitals"] = "mutated"
	assert_contains(_index.body_of("Vitals"), "var hp: int")  # internal state unchanged


func test_unknown_trait_is_absent() -> void:
	assert_false(_index.has("Ghost"))
	assert_eq(_index.body_of("Ghost"), "")
