extends "res://tests/framework/test_case.gd"
## Covers NavigationHistory — the index-based navigation list. The headline guarantee
## (`test_repeated_back_walks_strictly_older`) is the anti-ping-pong: Back, Back must visit
## progressively older entries, never oscillate.

func _h() -> NavigationHistory:
	return NavigationHistory.new()


func test_empty_has_no_navigation() -> void:
	var h := _h()
	assert_false(h.can_go_back())
	assert_false(h.can_go_forward())
	assert_null(h.back())
	assert_null(h.forward())
	assert_null(h.current())


func test_push_sets_current() -> void:
	var h := _h()
	h.push("a.gd", Vector2i(1, 0))
	assert_eq(h.current().path, "a.gd")
	assert_false(h.can_go_back())  # only one entry


## The anti-ping-pong guarantee: with a,b,c,d, repeated Back yields c, b, a — strictly older.
func test_repeated_back_walks_strictly_older() -> void:
	var h := _h()
	for p in ["a", "b", "c", "d"]:
		h.push(p, Vector2i.ZERO)
	assert_eq(h.back().path, "c")
	assert_eq(h.back().path, "b")
	assert_eq(h.back().path, "a")
	assert_null(h.back())
	assert_false(h.can_go_back())


func test_forward_after_back_returns_newer() -> void:
	var h := _h()
	for p in ["a", "b", "c"]:
		h.push(p, Vector2i.ZERO)
	h.back()  # -> b
	h.back()  # -> a
	assert_eq(h.forward().path, "b")
	assert_eq(h.forward().path, "c")
	assert_null(h.forward())


func test_push_after_back_truncates_forward() -> void:
	var h := _h()
	for p in ["a", "b", "c"]:
		h.push(p, Vector2i.ZERO)
	h.back()  # current = b, forward = [c]
	assert_true(h.can_go_forward())
	h.push("e", Vector2i.ZERO)  # a new navigation discards the forward (c)
	assert_false(h.can_go_forward())
	assert_eq(h.current().path, "e")
	assert_eq(h.back().path, "b")  # ...and a/b are still behind e


func test_back_preserves_caret() -> void:
	var h := _h()
	h.push("a.gd", Vector2i(7, 3))
	h.push("b.gd", Vector2i(0, 0))
	assert_eq(h.back().caret, Vector2i(7, 3))


func test_capped_to_max_entries_dropping_oldest() -> void:
	var h := _h()
	for i in 130:
		h.push("file_%d" % i, Vector2i.ZERO)
	var steps := 0
	while h.can_go_back():
		h.back()
		steps += 1
	assert_eq(steps, 99)  # 100 entries total -> 99 Back steps to reach the oldest kept
	assert_eq(h.current().path, "file_30")  # 0..29 evicted


func test_clear_empties() -> void:
	var h := _h()
	h.push("a", Vector2i.ZERO)
	h.clear()
	assert_null(h.current())
	assert_false(h.can_go_back())
