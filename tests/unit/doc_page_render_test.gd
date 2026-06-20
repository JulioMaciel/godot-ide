extends "res://tests/framework/test_case.gd"
## Covers DocPageRender — turning a ClassDocPage into the doc tab's RichTextLabel BBCode.


func _member(kind: ClassMemberDoc.Kind, name: String, sig: String, desc := "") -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = kind
	d.member_name = name
	d.signature = sig
	d.description = desc
	return d


func test_render_has_title_inherits_and_sections() -> void:
	var bb := DocPageRender.render(DocXmlSource.page("Sprite2D"))
	assert_contains(bb, "Sprite2D")
	assert_contains(bb, "Inherits:")
	assert_contains(bb, "Properties")
	assert_contains(bb, "Methods")
	assert_contains(bb, "texture")
	assert_contains(bb, "[font_size=")  # rich formatting


func test_member_block_includes_name_signature_and_prose() -> void:
	var bb := DocPageRender.member_block(_member(ClassMemberDoc.Kind.METHOD, "get_rect", "() -> Rect2", "Returns the boundary."))
	assert_contains(bb, "get_rect")
	assert_contains(bb, "() -> Rect2")
	assert_contains(bb, "Returns the boundary.")
	assert_contains(bb, "[b]")


func test_member_block_without_prose() -> void:
	var bb := DocPageRender.member_block(_member(ClassMemberDoc.Kind.PROPERTY, "frame", ": int"))
	assert_contains(bb, "frame")
	assert_contains(bb, ": int")
