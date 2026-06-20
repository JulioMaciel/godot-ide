extends "res://tests/framework/test_case.gd"
## Covers TextSearch.find_all / replace_all — non-overlapping matches as Vector2i(line, col),
## case sensitivity, whole-word matching, and right-to-left replacement.


func test_find_all_returns_line_column_positions() -> void:
	var hits := TextSearch.find_all("foo bar\nbaz foo", "foo", true, false)
	assert_eq(hits, [Vector2i(0, 0), Vector2i(1, 4)])


func test_find_all_case_insensitive() -> void:
	assert_size(TextSearch.find_all("Foo FOO foo", "foo", false, false), 3)
	assert_eq(TextSearch.find_all("Foo FOO foo", "foo", true, false), [Vector2i(0, 8)])


func test_find_all_whole_word_only() -> void:
	# "foobar" must not match whole-word "foo"; the standalone "foo" must.
	assert_eq(TextSearch.find_all("foobar foo", "foo", true, true), [Vector2i(0, 7)])


func test_empty_query_finds_nothing() -> void:
	assert_empty(TextSearch.find_all("anything", "", true, false))


func test_replace_all_replaces_every_match() -> void:
	assert_eq(TextSearch.replace_all("a x a x a", "a", "b", true, false), "b x b x b")


func test_replace_all_no_match_returns_original() -> void:
	assert_eq(TextSearch.replace_all("hello", "zzz", "q", true, false), "hello")
