extends "res://tests/framework/test_case.gd"
## Covers NavigationHistory — the back/forward stacks backing the Navigate Back/Forward shortcuts.


func test_back_returns_null_when_empty() -> void:
	var history := NavigationHistory.new()
	assert_null(history.back("res://a.gd", Vector2i.ZERO))


func test_forward_returns_null_when_empty() -> void:
	var history := NavigationHistory.new()
	assert_null(history.forward("res://a.gd", Vector2i.ZERO))


func test_can_go_back_and_forward_reflect_state() -> void:
	var history := NavigationHistory.new()
	assert_false(history.can_go_back())
	assert_false(history.can_go_forward())
	history.mark("res://a.gd", Vector2i.ZERO)
	assert_true(history.can_go_back())
	assert_false(history.can_go_forward())


func test_back_returns_marked_point_and_enables_forward() -> void:
	var history := NavigationHistory.new()
	history.mark("res://a.gd", Vector2i(1, 1))
	var point := history.back("res://b.gd", Vector2i(2, 2))
	assert_not_null(point)
	assert_eq(point.path, "res://a.gd")
	assert_eq(point.caret, Vector2i(1, 1))
	assert_true(history.can_go_forward())


func test_back_then_forward_round_trips_to_starting_position() -> void:
	var history := NavigationHistory.new()
	history.mark("res://a.gd", Vector2i(1, 1))
	var back_point := history.back("res://b.gd", Vector2i(2, 2))
	assert_eq(back_point.path, "res://a.gd")
	var forward_point := history.forward("res://a.gd", back_point.caret)
	assert_eq(forward_point.path, "res://b.gd")
	assert_eq(forward_point.caret, Vector2i(2, 2))


func test_mark_clears_pending_forward_history() -> void:
	var history := NavigationHistory.new()
	history.mark("res://a.gd", Vector2i.ZERO)
	history.back("res://b.gd", Vector2i.ZERO)
	assert_true(history.can_go_forward())
	history.mark("res://c.gd", Vector2i.ZERO)
	assert_false(history.can_go_forward())


func test_multiple_marks_pop_most_recent_first() -> void:
	var history := NavigationHistory.new()
	history.mark("res://a.gd", Vector2i.ZERO)
	history.mark("res://b.gd", Vector2i.ZERO)
	assert_eq(history.back("res://c.gd", Vector2i.ZERO).path, "res://b.gd")
	assert_eq(history.back("res://c.gd", Vector2i.ZERO).path, "res://a.gd")
	assert_null(history.back("res://c.gd", Vector2i.ZERO))


func test_back_history_is_capped_and_drops_oldest() -> void:
	var history := NavigationHistory.new()
	for i in 101:
		history.mark("res://file_%d.gd" % i, Vector2i.ZERO)
	var popped: Array[String] = []
	var point := history.back("res://current.gd", Vector2i.ZERO)
	while point != null:
		popped.append(point.path)
		point = history.back("res://current.gd", Vector2i.ZERO)
	assert_size(popped, 100)
	assert_false(popped.has("res://file_0.gd"), "oldest entry should have been evicted")
	assert_true(popped.has("res://file_100.gd"))
