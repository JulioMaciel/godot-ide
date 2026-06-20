extends "res://tests/framework/test_case.gd"
## Covers DocCommentMarkup — parsing a `##` doc line into styled segments with the Godot BBCode
## tags concealed. Returns [] when there is nothing to render (non-doc line, or a doc line with no
## recognized tag). The styling/drawing itself (DocCommentRenderer) is an overlay, exercised via e2e.


func _texts(segments: Array[DocCommentSegment]) -> PackedStringArray:
	var out := PackedStringArray()
	for seg in segments:
		out.append(seg.text)
	return out


func test_plain_comment_is_not_a_doc_line() -> void:
	assert_empty(DocCommentMarkup.parse("# just a comment"))
	assert_empty(DocCommentMarkup.parse("\tx = 1  # trailing"))


func test_doc_line_without_tags_returns_empty() -> void:
	# Nothing to conceal — the renderer leaves it to CodeEdit, so no segments.
	assert_empty(DocCommentMarkup.parse("## a plain documentation line"))


func test_code_tag_concealed_and_marked() -> void:
	var segs := DocCommentMarkup.parse("## use [code]&\"x\"[/code] here")
	assert_eq(_texts(segs), PackedStringArray(["## use ", "&\"x\"", " here"]))
	assert_false(segs[0].code)
	assert_true(segs[1].code)   # the inner run is code-styled
	assert_false(segs[2].code)


func test_bold_italic_underline_flags() -> void:
	var segs := DocCommentMarkup.parse("## [b]B[/b][i]I[/i][u]U[/u]")
	assert_eq(_texts(segs), PackedStringArray(["## ", "B", "I", "U"]))
	assert_true(segs[1].bold)
	assert_true(segs[2].italic)
	assert_true(segs[3].underline)


func test_color_tag_parsed() -> void:
	var segs := DocCommentMarkup.parse("## [color=#ff0000]red[/color] x")
	assert_eq(_texts(segs), PackedStringArray(["## ", "red", " x"]))
	assert_true(segs[1].has_color)
	assert_eq(segs[1].color, Color.RED)
	assert_false(segs[2].has_color)


func test_indented_doc_line() -> void:
	var segs := DocCommentMarkup.parse("\t\t## [b]hi[/b]")
	assert_eq(_texts(segs), PackedStringArray(["## ", "hi"]))
	assert_true(segs[1].bold)


func test_unknown_bracket_stays_literal() -> void:
	# `[note]` isn't a recognized tag, so it is not concealed — and with no real tag, nothing renders.
	assert_empty(DocCommentMarkup.parse("## see [note] below"))


func test_unknown_bracket_with_real_tag_is_kept() -> void:
	var segs := DocCommentMarkup.parse("## [note] [b]x[/b]")
	assert_eq(_texts(segs), PackedStringArray(["## [note] ", "x"]))
	assert_true(segs[1].bold)


func test_nested_styles_combine() -> void:
	var segs := DocCommentMarkup.parse("## [b][i]bi[/i][/b]")
	assert_eq(_texts(segs), PackedStringArray(["## ", "bi"]))
	assert_true(segs[1].bold)
	assert_true(segs[1].italic)
