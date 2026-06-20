extends "res://tests/framework/test_case.gd"
## Covers DocXmlSource — parsing the bundled Godot doc XML (prose + structure) for classes, builtin
## types and the global scope. Runs against the real res://docs/classes files (loaded from disk under
## the test scene), using stable, long-lived symbols.


func test_has_covers_classes_builtins_and_globals() -> void:
	assert_true(DocXmlSource.has("Node"))
	assert_true(DocXmlSource.has("String"))       # builtin type
	assert_true(DocXmlSource.has("Vector2"))       # builtin type
	assert_true(DocXmlSource.has("@GlobalScope"))  # globals
	assert_false(DocXmlSource.has("DefinitelyNotAClass"))


func test_page_parses_brief_inherits_and_chain() -> void:
	var page := DocXmlSource.page("Sprite2D")
	assert_contains(page.brief.to_lower(), "sprite")
	assert_eq(page.inherits_parent, "Node2D")
	assert_has(page.chain, "CanvasItem")
	assert_eq(page.chain[page.chain.size() - 1], "Object")


func test_page_members_carry_kind_and_type() -> void:
	var texture := DocXmlSource.page("Sprite2D").find_member("texture")
	assert_not_null(texture)
	assert_eq(texture.kind, ClassMemberDoc.Kind.PROPERTY)
	assert_eq(texture.type_name, "Texture2D")


func test_method_signature_has_return() -> void:
	var m := DocXmlSource.member("Sprite2D", "get_rect")
	assert_not_null(m)
	assert_eq(m.kind, ClassMemberDoc.Kind.METHOD)
	assert_contains(m.signature, "-> Rect2")


func test_member_resolves_up_inheritance_chain() -> void:
	# position is declared on Node2D; reachable from Sprite2D.
	assert_eq(DocXmlSource.declaring_class("Sprite2D", "position"), "Node2D")


func test_builtin_member_has_prose() -> void:
	var m := DocXmlSource.member("String", "capitalize")
	assert_not_null(m)
	assert_eq(m.kind, ClassMemberDoc.Kind.METHOD)
	assert_contains(m.description, "Changes the appearance")


func test_global_owner_resolves_utility_function() -> void:
	assert_eq(DocXmlSource.global_owner("print"), "@GlobalScope")
	assert_eq(DocXmlSource.global_owner("sin"), "@GlobalScope")
	assert_eq(DocXmlSource.global_owner("definitely_not_global"), "")


func test_unknown_page_is_empty() -> void:
	var page := DocXmlSource.page("DefinitelyNotAClass")
	assert_empty(page.members)
	assert_eq(page.brief, "")
