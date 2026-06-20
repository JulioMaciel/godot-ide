extends "res://tests/framework/test_case.gd"
## Covers SyntaxColorCatalog — the parallel id/label/example arrays driving the "Editor colours"
## menu, and describe().


func test_parallel_arrays_same_length() -> void:
	var n := SyntaxColorCatalog.ids().size()
	assert_eq(SyntaxColorCatalog.labels().size(), n)
	assert_eq(SyntaxColorCatalog.examples().size(), n)


func test_ids_start_with_keyword_category() -> void:
	assert_eq(SyntaxColorCatalog.ids()[0], SyntaxColorStore.CAT_KEYWORD)


func test_describe_known_id() -> void:
	var desc := SyntaxColorCatalog.describe(SyntaxColorStore.CAT_KEYWORD)
	assert_contains(desc, "Keywords")
	assert_contains(desc, "if, for")


func test_describe_unknown_id_is_empty() -> void:
	assert_eq(SyntaxColorCatalog.describe(&"cat:nonexistent"), "")


func test_includes_constant_and_string_categories() -> void:
	var ids := SyntaxColorCatalog.ids()
	assert_has(ids, SyntaxColorStore.CAT_CONSTANT)
	assert_has(ids, SyntaxColorStore.CAT_STRING)
	assert_has(ids, SyntaxColorStore.CAT_STRING_NAME)


func test_includes_comment_categories() -> void:
	var ids := SyntaxColorCatalog.ids()
	assert_has(ids, SyntaxColorStore.CAT_COMMENT)
	assert_has(ids, SyntaxColorStore.CAT_DOC_COMMENT)
	assert_contains(SyntaxColorCatalog.describe(SyntaxColorStore.CAT_DOC_COMMENT), "Doc comments")
