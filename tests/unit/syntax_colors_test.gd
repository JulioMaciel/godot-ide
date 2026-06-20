extends "res://tests/framework/settings_test_case.gd"
## Covers SyntaxColors — the resolver layering user overrides (SyntaxColorStore) over the
## ThemeProvider defaults. Resolution order per kind: per-name -> category -> default.
## Runs against an isolated temp Settings config (no overrides at start).


func test_type_color_default() -> void:
	assert_eq(SyntaxColors.type_color("int"), ThemeProvider.TYPE)


func test_type_color_per_name_override_wins() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.type_id("int"), Color(1, 0, 0))
	assert_eq(SyntaxColors.type_color("int"), Color(1, 0, 0))


func test_type_color_numeric_category_fallback() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_NUMERIC, Color(0, 1, 0))
	assert_eq(SyntaxColors.type_color("int"), Color(0, 1, 0))    # int is numeric
	assert_eq(SyntaxColors.type_color("String"), ThemeProvider.TYPE)  # non-numeric, no builtin override


func test_type_color_builtin_category_fallback() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_BUILTIN_TYPE, Color(0, 0, 1))
	assert_eq(SyntaxColors.type_color("String"), Color(0, 0, 1))


func test_user_class_per_name_beats_category() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.name_id("Foo"), Color(1, 0, 0))
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_USER_CLASS, Color(0, 1, 0))
	assert_eq(SyntaxColors.user_class_color("Foo"), Color(1, 0, 0))  # per-name wins
	assert_eq(SyntaxColors.user_class_color("Bar"), Color(0, 1, 0))  # falls back to category


func test_global_category_colors() -> void:
	assert_eq(SyntaxColors.keyword_color(), ThemeProvider.KEYWORD)
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_KEYWORD, Color(1, 0, 0))
	assert_eq(SyntaxColors.keyword_color(), Color(1, 0, 0))


func test_constant_color_default_and_override() -> void:
	assert_eq(SyntaxColors.constant_color(), ThemeProvider.CONSTANT)
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_CONSTANT, Color(1, 0, 0))
	assert_eq(SyntaxColors.constant_color(), Color(1, 0, 0))


func test_string_vs_string_name_default_distinct() -> void:
	assert_eq(SyntaxColors.string_color(), ThemeProvider.STRING)
	assert_eq(SyntaxColors.string_name_color(), ThemeProvider.STRING_NAME)
	assert_ne(SyntaxColors.string_color(), SyntaxColors.string_name_color())


func test_string_name_color_override() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_STRING_NAME, Color(1, 0, 0))
	assert_eq(SyntaxColors.string_name_color(), Color(1, 0, 0))
	assert_eq(SyntaxColors.string_color(), ThemeProvider.STRING)  # String untouched


func test_comment_vs_doc_comment_default_distinct() -> void:
	assert_eq(SyntaxColors.comment_color(), ThemeProvider.COMMENT)
	assert_eq(SyntaxColors.doc_comment_color(), ThemeProvider.DOC_COMMENT)
	assert_ne(SyntaxColors.comment_color(), SyntaxColors.doc_comment_color())


func test_doc_comment_color_override() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_DOC_COMMENT, Color(1, 0, 0))
	assert_eq(SyntaxColors.doc_comment_color(), Color(1, 0, 0))
	assert_eq(SyntaxColors.comment_color(), ThemeProvider.COMMENT)  # plain comment untouched


func test_has_user_override_false_by_default() -> void:
	assert_false(SyntaxColors.has_user_override("Creature"))


func test_has_user_override_false_for_category_only() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.CAT_USER_CLASS, Color(0, 1, 0))
	assert_false(SyntaxColors.has_user_override("Creature"))  # category isn't a per-name pick


func test_has_user_override_true_for_per_name() -> void:
	SyntaxColorStore.set_color(SyntaxColorStore.name_id("Creature"), Color(1, 0, 0))
	assert_true(SyntaxColors.has_user_override("Creature"))
