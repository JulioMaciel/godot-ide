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
