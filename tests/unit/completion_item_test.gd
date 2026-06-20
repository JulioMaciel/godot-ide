extends "res://tests/framework/test_case.gd"
## Covers the CompletionItem data class — construction defaults and the insert_text fallback.


func test_defaults_and_inserted_text_falls_back_to_text() -> void:
	var item := CompletionItem.new("foo", CompletionItem.Kind.FUNCTION)
	assert_eq(item.text, "foo")
	assert_eq(item.kind, CompletionItem.Kind.FUNCTION)
	assert_eq(item.location, CompletionItem.LOC_NATIVE)
	assert_eq(item.inserted_text(), "foo")  # no insert_text -> use text


func test_inserted_text_uses_insert_text_when_set() -> void:
	var item := CompletionItem.new("foo", CompletionItem.Kind.FUNCTION)
	item.insert_text = "foo()"
	assert_eq(item.inserted_text(), "foo()")


func test_location_ranking_constants() -> void:
	# Lower location sorts higher: local < user < native.
	assert_lt(CompletionItem.LOC_LOCAL, CompletionItem.LOC_USER)
	assert_lt(CompletionItem.LOC_USER, CompletionItem.LOC_NATIVE)
