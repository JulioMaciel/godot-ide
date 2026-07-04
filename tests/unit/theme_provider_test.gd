extends "res://tests/framework/test_case.gd"
## Covers ThemeProvider.build_theme — the CodeEdit font-type override that carries
## contextual-ligature (calt/liga) OpenType features.


func test_ligatures_enabled_sets_calt_and_liga_on() -> void:
	var theme := ThemeProvider.build_theme(15, true)
	var code_font: Font = theme.get_font(&"font", &"CodeEdit")
	assert_not_null(code_font)
	var font_variation := code_font as FontVariation
	assert_not_null(font_variation)
	var features: Dictionary = font_variation.opentype_features
	assert_eq(features.get("calt"), 1)
	assert_eq(features.get("liga"), 1)


func test_ligatures_disabled_sets_calt_and_liga_off() -> void:
	var theme := ThemeProvider.build_theme(15, false)
	var code_font: Font = theme.get_font(&"font", &"CodeEdit")
	var font_variation := code_font as FontVariation
	assert_not_null(font_variation)
	var features: Dictionary = font_variation.opentype_features
	assert_eq(features.get("calt"), 0)
	assert_eq(features.get("liga"), 0)


func test_font_size_still_applies() -> void:
	var theme := ThemeProvider.build_theme(22, true)
	assert_eq(theme.default_font_size, 22)
