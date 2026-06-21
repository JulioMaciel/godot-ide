extends "res://tests/framework/test_case.gd"
## Covers LocalSymbolCard — the BBCode rendered in the hover panel for a local var/const/parameter.


func test_variable_card_shows_name_type_and_kind() -> void:
	var card := LocalSymbolCard.render({name = "count", kind = "variable", type = "int", value = ""})
	assert_contains(card, "[b]")
	assert_contains(card, "count")
	assert_contains(card, "int")
	assert_contains(card, "variable")  # kind label


func test_constant_card_inlines_value() -> void:
	var card := LocalSymbolCard.render({name = "MAX", kind = "constant", type = "int", value = "99"})
	assert_contains(card, "MAX")
	assert_contains(card, "constant")
	assert_contains(card, "[code]99[/code]")


func test_untyped_symbol_omits_the_type_separator() -> void:
	var card := LocalSymbolCard.render({name = "loose", kind = "variable", type = "", value = ""})
	assert_contains(card, "loose")
	assert_contains(card, "variable")
	assert_true(not card.contains(":"))  # no `name : Type` separator when type is unknown


func test_member_card_qualifies_with_owner() -> void:
	var card := LocalSymbolCard.render({name = "health", kind = "variable", type = "int", owner = "Foo", value = ""})
	assert_contains(card, "Foo")
	assert_contains(card, "health")
	assert_contains(card, "int")


func test_card_includes_doc_comment_prose() -> void:
	var card := LocalSymbolCard.render({name = "hp", kind = "variable", type = "int", value = "", doc = "Current health points."})
	assert_contains(card, "Current health points.")


func test_empty_name_renders_nothing() -> void:
	assert_eq(LocalSymbolCard.render({name = "", kind = "variable", type = "int", value = ""}), "")
