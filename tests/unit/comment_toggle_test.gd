extends "res://tests/framework/test_case.gd"
## Covers CommentToggle — the pure `#`-line comment/uncomment block logic shared by the editor
## view (the edit) and the line gutter (the affordance glyph).

func test_is_commented_ignores_indentation() -> void:
	assert_true(CommentToggle.is_commented("# hi"))
	assert_true(CommentToggle.is_commented("\t\t#hi"))
	assert_false(CommentToggle.is_commented("var x := 1"))
	assert_false(CommentToggle.is_commented("   "))  # blank is not "commented"

func test_comment_line_inserts_hash_at_first_nonspace() -> void:
	assert_eq(CommentToggle.comment_line("var x := 1"), "# var x := 1")
	assert_eq(CommentToggle.comment_line("\tvar x := 1"), "\t# var x := 1")  # indentation preserved

func test_uncomment_line_strips_hash_and_one_space() -> void:
	assert_eq(CommentToggle.uncomment_line("# var x := 1"), "var x := 1")
	assert_eq(CommentToggle.uncomment_line("\t#var x"), "\tvar x")        # no following space to strip
	assert_eq(CommentToggle.uncomment_line("var x := 1"), "var x := 1")   # nothing to uncomment

func test_comment_then_uncomment_round_trips() -> void:
	var original := "\tprint(\"x\")"
	assert_eq(CommentToggle.uncomment_line(CommentToggle.comment_line(original)), original)

func test_should_comment_true_when_any_line_uncommented() -> void:
	assert_true(CommentToggle.should_comment(PackedStringArray(["# a", "b"])))   # mixed → comment
	assert_false(CommentToggle.should_comment(PackedStringArray(["# a", "# b"]))) # all commented → uncomment
	assert_false(CommentToggle.should_comment(PackedStringArray(["", "   "])))    # all blank → no-op (false)

func test_toggle_block_comments_skipping_blanks() -> void:
	var input := PackedStringArray(["var a := 1", "", "\tvar b := 2"])
	var out := CommentToggle.toggle(input)
	assert_eq(out, PackedStringArray(["# var a := 1", "", "\t# var b := 2"]))

func test_toggle_block_uncomments_when_all_commented() -> void:
	var input := PackedStringArray(["# var a := 1", "\t# var b := 2"])
	var out := CommentToggle.toggle(input)
	assert_eq(out, PackedStringArray(["var a := 1", "\tvar b := 2"]))

func test_selection_range_no_selection_is_caret_line() -> void:
	assert_eq(CommentToggle.selection_range(false, 5, 0, 0, 0), Vector2i(5, 5))

func test_selection_range_drops_trailing_line_at_column_zero() -> void:
	# A selection from line 2 to the very start (col 0) of line 5 covers lines 2..4.
	assert_eq(CommentToggle.selection_range(true, 5, 2, 5, 0), Vector2i(2, 4))
	# A selection ending mid-line on line 5 includes line 5.
	assert_eq(CommentToggle.selection_range(true, 5, 2, 5, 3), Vector2i(2, 5))
