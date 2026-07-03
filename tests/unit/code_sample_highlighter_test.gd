extends "res://tests/framework/settings_test_case.gd"
## Covers CodeSampleHighlighter: keywords/strings/numbers/comments get their real syntax color
## (not one flat color), and literal brackets in the sample are escaped for RichTextLabel BBCode.

func test_keyword_gets_keyword_color() -> void:
	var hex := ThemeProvider.KEYWORD.to_html(false)
	assert_eq(CodeSampleHighlighter.to_bbcode("var"), "[color=#%s]var[/color]" % hex)

func test_string_gets_string_color() -> void:
	var hex := ThemeProvider.STRING.to_html(false)
	assert_contains(CodeSampleHighlighter.to_bbcode('"hp"'), "[color=#%s]\"hp\"[/color]" % hex)

func test_string_name_gets_distinct_color_from_plain_string() -> void:
	var out := CodeSampleHighlighter.to_bbcode('&"hp"')
	assert_contains(out, ThemeProvider.STRING_NAME.to_html(false))
	assert_true(ThemeProvider.STRING_NAME != ThemeProvider.STRING)

func test_number_gets_number_color() -> void:
	var hex := ThemeProvider.NUMBER.to_html(false)
	assert_contains(CodeSampleHighlighter.to_bbcode("var x := 100"), "[color=#%s]100[/color]" % hex)

func test_comment_gets_comment_color() -> void:
	var hex := ThemeProvider.COMMENT.to_html(false)
	assert_contains(CodeSampleHighlighter.to_bbcode("# a note"), "[color=#%s]# a note[/color]" % hex)

func test_literal_brackets_are_escaped() -> void:
	var out := CodeSampleHighlighter.to_bbcode("d[\"hp\"]")
	assert_contains(out, "[lb]")
	assert_contains(out, "[rb]")

func test_not_all_one_color() -> void:
	# Regression: the old code block colored the whole sample a single flat color.
	var out := CodeSampleHighlighter.to_bbcode('var hp := 100   # "life"')
	assert_contains(out, ThemeProvider.KEYWORD.to_html(false))
	assert_contains(out, ThemeProvider.NUMBER.to_html(false))
	assert_contains(out, ThemeProvider.COMMENT.to_html(false))
