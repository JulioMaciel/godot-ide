extends "res://tests/framework/test_case.gd"
## Covers ClosedTabsHistory — the LIFO stack backing the "Reopen Closed Tab" shortcut.

func _always_closed(_path: String) -> bool:
	return false


func test_pop_next_returns_most_recently_closed_first() -> void:
	var history := ClosedTabsHistory.new()
	history.record("res://a.gd", Vector2i.ZERO)
	history.record("res://b.gd", Vector2i.ZERO)
	assert_eq(history.pop_next(_always_closed), "res://b.gd")
	assert_eq(history.pop_next(_always_closed), "res://a.gd")
	assert_eq(history.pop_next(_always_closed), "")


func test_pop_next_skips_paths_already_open() -> void:
	var history := ClosedTabsHistory.new()
	history.record("res://a.gd", Vector2i.ZERO)
	history.record("res://b.gd", Vector2i.ZERO)
	var is_open := func(path: String) -> bool: return path == "res://b.gd"
	assert_eq(history.pop_next(is_open), "res://a.gd")


func test_caret_of_returns_recorded_position() -> void:
	var history := ClosedTabsHistory.new()
	history.record("res://a.gd", Vector2i(4, 2))
	assert_eq(history.caret_of("res://a.gd"), Vector2i(4, 2))


func test_caret_of_defaults_to_zero_for_unknown_path() -> void:
	var history := ClosedTabsHistory.new()
	assert_eq(history.caret_of("res://missing.gd"), Vector2i.ZERO)


func test_record_again_moves_path_to_most_recent_and_updates_caret() -> void:
	var history := ClosedTabsHistory.new()
	history.record("res://a.gd", Vector2i.ZERO)
	history.record("res://b.gd", Vector2i.ZERO)
	history.record("res://a.gd", Vector2i(7, 1))
	assert_eq(history.pop_next(_always_closed), "res://a.gd")
	assert_eq(history.caret_of("res://a.gd"), Vector2i(7, 1))


func test_forget_removes_path_and_caret() -> void:
	var history := ClosedTabsHistory.new()
	history.record("res://a.gd", Vector2i(1, 1))
	history.forget("res://a.gd")
	assert_eq(history.pop_next(_always_closed), "")
	assert_eq(history.caret_of("res://a.gd"), Vector2i.ZERO)


func test_history_is_capped_and_drops_oldest() -> void:
	var history := ClosedTabsHistory.new()
	for i in 51:
		history.record("res://file_%d.gd" % i, Vector2i.ZERO)
	var popped: Array[String] = []
	var next := history.pop_next(_always_closed)
	while not next.is_empty():
		popped.append(next)
		next = history.pop_next(_always_closed)
	assert_size(popped, 50)
	assert_false(popped.has("res://file_0.gd"), "oldest entry should have been evicted")
	assert_true(popped.has("res://file_50.gd"))
