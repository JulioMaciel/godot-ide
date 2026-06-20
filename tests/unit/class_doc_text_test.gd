extends "res://tests/framework/test_case.gd"
## Covers ClassDocText — rendering a ClassDocPage into the read-only doc tab's text, and the shared
## per-member line format reused by the hover card.


func _member(kind: ClassMemberDoc.Kind, name: String, sig: String, is_static := false) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = kind
	d.member_name = name
	d.signature = sig
	d.is_static = is_static
	return d


func test_member_line_per_kind() -> void:
	assert_eq(ClassDocText.member_line(_member(ClassMemberDoc.Kind.PROPERTY, "position", ": Vector2")), "var position: Vector2")
	assert_eq(ClassDocText.member_line(_member(ClassMemberDoc.Kind.METHOD, "get_rect", "() -> Rect2")), "func get_rect() -> Rect2")
	assert_eq(ClassDocText.member_line(_member(ClassMemberDoc.Kind.SIGNAL, "ready", "()")), "signal ready()")
	assert_eq(ClassDocText.member_line(_member(ClassMemberDoc.Kind.CONSTANT, "FLAG", " = 3")), "const FLAG = 3")
	assert_eq(ClassDocText.member_line(_member(ClassMemberDoc.Kind.ENUM, "Mode", " { A, B }")), "enum Mode { A, B }")


func test_member_line_static_prefix() -> void:
	var d := _member(ClassMemberDoc.Kind.METHOD, "create", "() -> Object", true)
	assert_eq(ClassDocText.member_line(d), "static func create() -> Object")


func test_render_has_header_chain_and_sections() -> void:
	var text := ClassDocText.render(ClassDocIndex.page("Node2D"))
	assert_contains(text, "# Node2D")
	assert_contains(text, "# Inherits:")
	assert_contains(text, "── Properties ──")
	assert_contains(text, "── Methods ──")
	assert_contains(text, "var position")
	assert_contains(text, "func ")


func test_render_attributes_inherited_members() -> void:
	# Node2D's reference includes members inherited from ancestors, flagged with a "from X" divider.
	var text := ClassDocText.render(ClassDocIndex.page("Node2D"))
	assert_contains(text, "# from ")


func test_render_unknown_class_is_graceful() -> void:
	var text := ClassDocText.render(ClassDocIndex.page("DefinitelyNotAClass"))
	assert_contains(text, "no engine class")
