extends "res://tests/framework/test_case.gd"
## Covers EnumStrenumConvert — converts between `enum Name { A, B }` and `strenum Name: a, b`,
## dropping member values/comments.


func test_enum_to_strenum_lowercases_members() -> void:
	assert_eq(EnumStrenumConvert.to_strenum("enum Direction { NORTH, SOUTH }"), "strenum Direction: north, south")


func test_enum_to_strenum_drops_values_and_comments() -> void:
	assert_eq(EnumStrenumConvert.to_strenum("enum E { A = 1, B = 2 }"), "strenum E: a, b")


func test_strenum_to_enum_uppercases_members() -> void:
	assert_eq(EnumStrenumConvert.to_enum("strenum Direction: north, south"), "enum Direction { NORTH, SOUTH }")


func test_non_declaration_returns_empty() -> void:
	assert_eq(EnumStrenumConvert.to_strenum("var x = 1"), "")
	assert_eq(EnumStrenumConvert.to_enum("var x = 1"), "")
