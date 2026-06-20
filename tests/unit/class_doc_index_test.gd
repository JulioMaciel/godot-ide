extends "res://tests/framework/test_case.gd"
## Covers ClassDocIndex — structured docs built from ClassDB introspection (available headless).
## Uses stable, long-lived engine classes so assertions don't churn across Godot versions.


func test_exists_reports_engine_classes() -> void:
	assert_true(ClassDocIndex.exists("Node"))
	assert_false(ClassDocIndex.exists("DefinitelyNotAClass"))


func test_inheritance_chain_walks_to_object() -> void:
	var chain := ClassDocIndex.inheritance_chain("Node2D")
	assert_has(chain, "CanvasItem")
	assert_has(chain, "Node")
	assert_eq(chain[chain.size() - 1], "Object")


func test_object_has_empty_chain() -> void:
	assert_empty(ClassDocIndex.inheritance_chain("Object"))


func test_page_collects_members() -> void:
	var page := ClassDocIndex.page("Node2D")
	assert_eq(page.cls, "Node2D")
	assert_not_empty(page.members)
	assert_not_empty(page.members_of_kind(ClassMemberDoc.Kind.PROPERTY))
	assert_not_empty(page.members_of_kind(ClassMemberDoc.Kind.METHOD))


func test_member_property_carries_type() -> void:
	var doc := ClassDocIndex.member("Node", "name")
	assert_not_null(doc)
	assert_eq(doc.kind, ClassMemberDoc.Kind.PROPERTY)
	assert_eq(doc.declared_in, "Node")
	assert_eq(doc.type_name, "StringName")


func test_member_method_has_signature_and_return() -> void:
	var doc := ClassDocIndex.member("Node", "get_parent")
	assert_not_null(doc)
	assert_eq(doc.kind, ClassMemberDoc.Kind.METHOD)
	assert_contains(doc.signature, "->")  # has a return type


func test_member_signal_resolves() -> void:
	var doc := ClassDocIndex.member("Node", "ready")
	assert_not_null(doc)
	assert_eq(doc.kind, ClassMemberDoc.Kind.SIGNAL)


func test_member_constant_resolves() -> void:
	var doc := ClassDocIndex.member("Object", "NOTIFICATION_POSTINITIALIZE")
	assert_not_null(doc)
	assert_eq(doc.kind, ClassMemberDoc.Kind.CONSTANT)


func test_declaring_class_points_at_real_owner() -> void:
	# position is declared on Node2D even when reached through a Sprite2D.
	assert_eq(ClassDocIndex.declaring_class("Sprite2D", "position"), "Node2D")


func test_unknown_member_is_null() -> void:
	assert_null(ClassDocIndex.member("Node", "definitely_not_a_member"))
	assert_null(ClassDocIndex.member("DefinitelyNotAClass", "foo"))
