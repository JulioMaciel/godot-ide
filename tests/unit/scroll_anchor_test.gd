extends "res://tests/framework/node_test_case.gd"
## ScrollAnchor keeps a CodeEditorView's first visible line fixed across the line-adding sugar
## transforms, instead of letting the edited line drift to the viewport bottom (the user's
## complaint). Needs a real sized viewport so the visible-line math is meaningful, so the window +
## view are sized and frames pumped before measuring. The unit tests drive ScrollAnchor directly
## (manually scrolling the view away, then asserting restore() re-pins); the integration tests run
## the real sugar transforms end to end.

const _LINES := 200


## A 200-line buffer in a real ~18-line viewport, scrolled down so a window of lines shows. `special`
## (when given) replaces line `special_idx` so a specific trigger sits inside the visible window.
func _make_view(special_idx: int = -1, special: String = "") -> CodeEditorView:
	tree.root.size = Vector2i(900, 700)
	var lines := PackedStringArray()
	for i in _LINES:
		lines.append(special if i == special_idx else ("var n%d %d" % [i, i]))
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", "\n".join(lines)), GdScriptHighlighterFactory.create(""), 4)
	view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.size = Vector2(800, 500)
	return view


func _scroll_to(view: CodeEditorView, top_line: float) -> void:
	view.scroll_vertical = top_line
	await _await_frames(2)


# --- ScrollAnchor unit behaviour (driven directly) ---

func test_restore_repins_first_visible_line() -> void:
	var view := _make_view()
	await _await_frames(3)
	await _scroll_to(view, 30.0)
	var anchor := ScrollAnchor.new(view)  # captures first visible = 30
	# Simulate the view having scrolled away during an edit, caret still inside the original window.
	await _scroll_to(view, 80.0)
	view.set_caret_line(33)
	await _await_frames(1)
	anchor.restore()
	await _await_frames(1)
	assert_eq(view.get_first_visible_line(), 30)  # top re-pinned to where it was


func test_restore_nudges_to_keep_caret_visible_when_below() -> void:
	var view := _make_view()
	await _await_frames(3)
	await _scroll_to(view, 30.0)
	var last_before := view.get_last_full_visible_line()
	var anchor := ScrollAnchor.new(view)
	# Caret ends up below the original bottom (as a big block expansion would do).
	await _scroll_to(view, 80.0)
	var caret := last_before + 12
	view.set_caret_line(caret)
	await _await_frames(1)
	anchor.restore()
	await _await_frames(1)
	# Caret must stay on screen — within the (full-or-partial) bottom, not above the top.
	assert_true(view.get_caret_line() >= view.get_first_visible_line(), "caret above viewport top")
	assert_true(view.get_caret_line() <= view.get_last_full_visible_line() + 1, "caret below viewport bottom")


# A whole-buffer replace (set_document_text — as the right-click return-type picker uses) resets
# scroll and re-adjusts to the caret, dragging the edited line to the bottom. The anchor pins the top.
func test_restore_holds_top_across_whole_buffer_replace() -> void:
	var view := _make_view()
	await _await_frames(3)
	await _scroll_to(view, 50.0)
	var top_before := view.get_first_visible_line()
	var caret_line := top_before + 5  # stays inside the original window
	var replaced := view.text + "\n# trailing change"  # genuinely different text
	var anchor := ScrollAnchor.new(view)
	view.set_document_text(replaced, caret_line, 0)
	anchor.restore()
	await _await_frames(2)
	assert_eq(view.get_first_visible_line(), top_before)  # top held despite the full replace


# --- Integration through the real sugar transforms ---

func test_var_value_enter_keeps_first_visible_line() -> void:
	var view := _make_view()
	await _await_frames(3)
	await _scroll_to(view, 50.0)
	var top_before := view.get_first_visible_line()
	var edit_line := top_before + 2  # comfortably inside the viewport
	view.set_caret_line(edit_line)
	view.set_caret_column(view.get_line(edit_line).length())
	assert_true(view._try_expand_var_value())
	await _await_frames(2)
	assert_eq(view.get_line(edit_line), "var n%d: int = %d" % [edit_line, edit_line])
	assert_eq(view.get_first_visible_line(), top_before)  # top did not drift


func test_return_type_enter_keeps_first_visible_line() -> void:
	var top_before := 50
	var edit_line := top_before + 2
	var view := _make_view(edit_line, "func compute():")
	await _await_frames(3)
	await _scroll_to(view, float(top_before))
	view.set_caret_line(edit_line)
	view.set_caret_column(view.get_line(edit_line).length())
	assert_true(view._try_add_return_type())
	await _await_frames(2)
	assert_eq(view.get_line(edit_line), "func compute() -> void:")
	assert_eq(view.get_first_visible_line(), top_before)


func test_strenum_enter_keeps_first_visible_line() -> void:
	var top_before := 50
	var edit_line := top_before + 2
	var view := _make_view(edit_line, "strenum Quality: common, rare")
	await _await_frames(3)
	await _scroll_to(view, float(top_before))
	view.set_caret_line(edit_line)
	view.set_caret_column(view.get_line(edit_line).length())
	assert_true(view._try_expand_strenum())
	await _await_frames(2)
	assert_lt(view.get_line_count(), _LINES)  # the sugar line was removed (the file is created elsewhere)
	assert_eq(view.get_first_visible_line(), top_before)  # the top held
