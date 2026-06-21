extends "res://tests/framework/test_case.gd"
## Covers NavigationTracker — the VSCode/Rider navigation model over an index-based history. These
## tests encode the BEHAVIOUR (not the implementation), so the reported gaps can't regress:
##  - significant SAME-FILE caret jumps are recorded (not only tab switches);
##  - switching file/panel (a different path) is recorded — one global timeline, not per-panel;
##  - repeated Back walks strictly OLDER (no ping-pong), even with the landing notes the shell feeds
##    back after each jump.

func _t() -> NavigationTracker:
	return NavigationTracker.new()


func test_single_location_has_no_back() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i(3, 0))
	assert_false(nav.can_go_back())


## Gap #1: a large same-file caret jump records, so Back returns to the origin line.
func test_large_same_file_jump_is_recorded() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i(5, 0))
	nav.note("a.gd", Vector2i(5 + NavigationTracker.JUMP_LINE_THRESHOLD, 0))
	assert_true(nav.can_go_back())
	assert_eq(nav.back().caret, Vector2i(5, 0))


func test_small_same_file_moves_do_not_record() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i(0, 0))
	for i in range(1, NavigationTracker.JUMP_LINE_THRESHOLD):
		nav.note("a.gd", Vector2i(i, 0))
	assert_false(nav.can_go_back())


## Gap #2: different file/panel always records (one shared timeline across panels).
func test_switching_file_or_panel_records() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i(2, 0))
	nav.note("b.gd", Vector2i(9, 0))  # different file / panel
	assert_eq(nav.back().path, "a.gd")


## THE regression: Back, Back must reach progressively older entries — never ping-pong. Mirrors how
## the shell drives it: after each Back it re-notes the landed location (the suppressed jump's caret).
func test_repeated_back_walks_older_not_pingpong() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i.ZERO)
	nav.note("b.gd", Vector2i.ZERO)
	nav.note("c.gd", Vector2i.ZERO)
	nav.note("d.gd", Vector2i.ZERO)  # at d; timeline a,b,c,d

	var p1 := nav.back()
	assert_eq(p1.path, "c.gd")
	nav.note("c.gd", Vector2i.ZERO)  # landing note must NOT fork history

	var p2 := nav.back()
	assert_eq(p2.path, "b.gd", "second Back must go OLDER (to b), not ping-pong back to c/d")
	nav.note("b.gd", Vector2i.ZERO)

	var p3 := nav.back()
	assert_eq(p3.path, "a.gd")
	assert_false(nav.can_go_back())


func test_back_then_forward_round_trips() -> void:
	var nav := _t()
	for p in ["a.gd", "b.gd", "c.gd"]:
		nav.note(p, Vector2i.ZERO)
	nav.note(nav.back().path, Vector2i.ZERO)  # -> b (+ landing note)
	nav.note(nav.back().path, Vector2i.ZERO)  # -> a
	assert_eq(nav.forward().path, "b.gd")
	assert_eq(nav.forward().path, "c.gd")


## A landing note after Back is deduped against the current entry — it must not create a new entry.
func test_landing_note_does_not_fork_history() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i.ZERO)
	nav.note("b.gd", Vector2i.ZERO)
	nav.note("c.gd", Vector2i.ZERO)
	var p := nav.back()  # -> b
	assert_eq(p.path, "b.gd")
	nav.note("b.gd", Vector2i.ZERO)  # landing
	assert_true(nav.can_go_forward(), "forward to c must survive the landing note")
	assert_eq(nav.forward().path, "c.gd")


## A genuine new jump after Back truncates the forward history (like a browser).
func test_new_jump_after_back_truncates_forward() -> void:
	var nav := _t()
	for p in ["a.gd", "b.gd", "c.gd"]:
		nav.note(p, Vector2i.ZERO)
	nav.note(nav.back().path, Vector2i.ZERO)  # -> b
	nav.note("e.gd", Vector2i.ZERO)           # new navigation
	assert_false(nav.can_go_forward())
	assert_eq(nav.back().path, "b.gd")


func test_suppressed_notes_do_not_record() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i.ZERO)
	nav.set_suppressed(true)
	nav.note("b.gd", Vector2i(99, 0))
	nav.set_suppressed(false)
	assert_false(nav.can_go_back())


func test_record_forces_a_short_hop() -> void:
	var nav := _t()
	nav.note("a.gd", Vector2i(5, 0))
	nav.record("a.gd", Vector2i(7, 0))  # explicit nav, only 2 lines — still recorded
	assert_eq(nav.back().caret, Vector2i(5, 0))


func test_reset_to_replaces_history_with_one_entry() -> void:
	var nav := _t()
	for p in ["a.gd", "b.gd", "c.gd"]:
		nav.note(p, Vector2i.ZERO)
	nav.reset_to("only.gd", Vector2i(4, 0))
	assert_false(nav.can_go_back())
	assert_false(nav.can_go_forward())
	# A subsequent jump records from the reset location.
	nav.note("next.gd", Vector2i.ZERO)
	assert_eq(nav.back().path, "only.gd")
