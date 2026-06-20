extends "res://tests/framework/test_case.gd"
## Covers SymbolCard — the BBCode rendered in the hover panel for a resolved engine symbol.


func _member(kind: ClassMemberDoc.Kind, name: String, declared_in: String, sig: String) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = kind
	d.member_name = name
	d.declared_in = declared_in
	d.signature = sig
	return d


func test_member_card_includes_owner_name_kind_and_signature() -> void:
	var card := SymbolCard.member(_member(ClassMemberDoc.Kind.PROPERTY, "position", "Node2D", ": Vector2"))
	assert_contains(card, "[b]")
	assert_contains(card, "Node2D")
	assert_contains(card, "position")
	assert_contains(card, "property")        # kind label
	assert_contains(card, "var position: Vector2")  # reused member line
	assert_contains(card, "[code]")


func test_class_card_lists_inheritance() -> void:
	var card := SymbolCard.cls("Sprite2D", PackedStringArray(["Node2D", "CanvasItem"]))
	assert_contains(card, "Sprite2D")
	assert_contains(card, "class")
	assert_contains(card, "Node2D < CanvasItem")


func test_class_card_without_chain() -> void:
	var card := SymbolCard.cls("Object", PackedStringArray())
	assert_contains(card, "Object")
	assert_contains(card, "class")
