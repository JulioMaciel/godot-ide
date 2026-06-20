extends "res://tests/framework/test_case.gd"
## Covers SymbolCard — the BBCode rendered in the hover panel for a resolved engine symbol (incl. prose).


func _member(kind: ClassMemberDoc.Kind, name: String, declared_in: String, sig: String, desc := "") -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = kind
	d.member_name = name
	d.declared_in = declared_in
	d.signature = sig
	d.description = desc
	return d


func test_member_card_includes_owner_kind_signature_and_prose() -> void:
	var card := SymbolCard.member(_member(ClassMemberDoc.Kind.PROPERTY, "position", "Node2D", ": Vector2", "The node position."))
	assert_contains(card, "[b]")
	assert_contains(card, "Node2D")
	assert_contains(card, "position")
	assert_contains(card, "property")           # kind label
	assert_contains(card, "var position: Vector2")  # declaration_line
	assert_contains(card, "The node position.")     # prose


func test_member_card_without_prose() -> void:
	var card := SymbolCard.member(_member(ClassMemberDoc.Kind.METHOD, "get_rect", "Sprite2D", "() -> Rect2"))
	assert_contains(card, "func get_rect() -> Rect2")


func test_class_card_lists_inheritance_and_brief() -> void:
	var card := SymbolCard.cls("Sprite2D", PackedStringArray(["Node2D", "CanvasItem"]), "A sprite node.")
	assert_contains(card, "Sprite2D")
	assert_contains(card, "class")
	assert_contains(card, "Node2D < CanvasItem")
	assert_contains(card, "A sprite node.")


func test_class_card_without_chain() -> void:
	var card := SymbolCard.cls("Object", PackedStringArray())
	assert_contains(card, "Object")
	assert_contains(card, "class")
