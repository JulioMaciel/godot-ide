extends "res://tests/framework/test_case.gd"
## Covers BuiltinTypeMembers — the curated member->type maps for built-in Variant types that
## ClassDB can't introspect (so chains like `position.x -> float` resolve).


func _member_type(type_name: String, member: String) -> String:
	for item in BuiltinTypeMembers.members_of(type_name):
		if item.text == member:
			return item.type_name
	return "<missing>"


func test_has_type() -> void:
	assert_true(BuiltinTypeMembers.has_type("Vector2"))
	assert_true(BuiltinTypeMembers.has_type("String"))
	assert_false(BuiltinTypeMembers.has_type("Node"))  # in ClassDB, not this table


func test_member_types_resolve() -> void:
	assert_eq(_member_type("Vector2", "x"), "float")
	assert_eq(_member_type("Vector2", "normalized"), "Vector2")
	assert_eq(_member_type("String", "length"), "int")
	assert_eq(_member_type("String", "split"), "PackedStringArray")


func test_unknown_type_has_no_members() -> void:
	assert_empty(BuiltinTypeMembers.members_of("NotAType"))
