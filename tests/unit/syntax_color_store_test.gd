extends "res://tests/framework/settings_test_case.gd"
## Covers SyntaxColorStore — pure target-id builders/constants AND the Settings-backed
## has/color_of/set_color/clear/clear_all (run against an isolated temp Settings config).


func test_type_id() -> void:
	assert_eq(SyntaxColorStore.type_id("int"), "type:int")
	assert_eq(SyntaxColorStore.type_id("Vector2"), "type:Vector2")


func test_name_id() -> void:
	assert_eq(SyntaxColorStore.name_id("Creature"), "name:Creature")


func test_category_constants() -> void:
	assert_eq(SyntaxColorStore.CAT_KEYWORD, "cat:keyword")
	assert_eq(SyntaxColorStore.CAT_FUNCTION, "cat:function")


func test_no_override_initially() -> void:
	assert_false(SyntaxColorStore.has(SyntaxColorStore.type_id("int")))


func test_set_and_get_color() -> void:
	var id := SyntaxColorStore.type_id("int")
	SyntaxColorStore.set_color(id, Color(1, 0, 0))
	assert_true(SyntaxColorStore.has(id))
	assert_eq(SyntaxColorStore.color_of(id), Color(1, 0, 0))


func test_clear_single() -> void:
	var id := SyntaxColorStore.type_id("int")
	SyntaxColorStore.set_color(id, Color(1, 0, 0))
	SyntaxColorStore.clear(id)
	assert_false(SyntaxColorStore.has(id))


func test_clear_all() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_KEYWORD, Color(1, 0, 0))
	SyntaxColorStore.set_color(SyntaxColorStore.type_id("int"), Color(0, 1, 0))
	SyntaxColorStore.clear_all()
	assert_false(SyntaxColorStore.has(SyntaxColorStore.CAT_KEYWORD))
	assert_false(SyntaxColorStore.has(SyntaxColorStore.type_id("int")))
