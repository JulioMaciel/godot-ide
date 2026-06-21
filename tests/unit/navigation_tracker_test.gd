extends "res://tests/framework/test_case.gd"
## Covers NavigationTracker — the VSCode/Rider navigation model. These tests encode the BEHAVIOUR the
## feature is meant to have (not just whatever the implementation does), so the two reported gaps
## can't regress: (1) significant SAME-FILE caret jumps must be recorded, not only tab switches;
## (2) switching focus to a different file/panel must be recorded. `note()` is fed from every cursor
## event of whichever view is focused in any panel, so a different path = a different file OR panel.

func _tracker() -> NavigationTracker:
	return NavigationTracker.new()


func test_no_history_from_a_single_location() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(3, 0))
	assert_false(nav.can_go_back())


## Gap #1: a large same-file caret jump (>= threshold lines) records the spot jumped FROM.
func test_large_same_file_jump_records_origin() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(5, 0))
	nav.note("res://a.gd", Vector2i(5 + NavigationTracker.JUMP_LINE_THRESHOLD, 0))  # jump down
	assert_true(nav.can_go_back())
	assert_eq(nav.back().caret, Vector2i(5, 0))


## Small line-by-line moves (typing, arrowing) must NOT create history noise.
func test_small_same_file_moves_do_not_record() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(0, 0))
	for i in range(1, NavigationTracker.JUMP_LINE_THRESHOLD):  # each step < threshold from the last
		nav.note("res://a.gd", Vector2i(i, 0))
	assert_false(nav.can_go_back())


## A series of small moves that *accumulate* past the threshold still doesn't record (the jump is
## measured against the immediately-previous position, not a distant anchor) — matches VSCode.
func test_accumulated_small_moves_do_not_record() -> void:
	var nav := _tracker()
	for i in 40:
		nav.note("res://a.gd", Vector2i(i, 0))  # 40 single-line steps
	assert_false(nav.can_go_back())


## Gap #2: moving to a different file/panel (different path) always records, regardless of distance.
func test_switching_file_or_panel_records_origin() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(2, 1))
	nav.note("res://b.gd", Vector2i(0, 0))  # different file / panel
	assert_true(nav.can_go_back())
	var point := nav.back()
	assert_eq(point.path, "res://a.gd")
	assert_eq(point.caret, Vector2i(2, 1))


func test_back_then_forward_round_trips_a_same_file_jump() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(1, 0))
	nav.note("res://a.gd", Vector2i(50, 0))  # jump
	var back_point := nav.back()
	assert_eq(back_point.caret, Vector2i(1, 0))
	# The jump back re-notes line 1 under suppression (mirrors the shell during a Back jump).
	nav.set_suppressed(true)
	nav.note("res://a.gd", Vector2i(1, 0))
	nav.set_suppressed(false)
	var fwd := nav.forward()
	assert_eq(fwd.caret, Vector2i(50, 0))


func test_suppressed_notes_update_current_without_recording() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(0, 0))
	nav.set_suppressed(true)
	nav.note("res://b.gd", Vector2i(99, 0))  # a big cross-file move, but suppressed
	nav.set_suppressed(false)
	assert_false(nav.can_go_back())
	# ...and "current" moved to b, so the next real jump records FROM b, not a.
	nav.note("res://c.gd", Vector2i(0, 0))
	assert_eq(nav.back().path, "res://b.gd")


func test_record_current_forces_a_short_hop_to_be_recorded() -> void:
	var nav := _tracker()
	nav.note("res://a.gd", Vector2i(5, 0))
	nav.record_current()  # explicit nav (F12) — record even though no jump-distance move happened
	assert_true(nav.can_go_back())
	assert_eq(nav.back().caret, Vector2i(5, 0))


func test_empty_path_is_ignored() -> void:
	var nav := _tracker()
	nav.note("", Vector2i.ZERO)  # e.g. a doc-page tab the shell maps to ""
	nav.note("res://a.gd", Vector2i(0, 0))
	assert_false(nav.can_go_back())
