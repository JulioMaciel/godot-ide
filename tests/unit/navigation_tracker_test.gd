extends "res://tests/framework/test_case.gd"
## Covers NavigationTracker — the bridge from active-document changes to NavigationHistory. The
## regression this guards: history must record the location being LEFT from the tracker's own
## remembered "current", NOT the live editor view — because single-click preview browsing frees the
## outgoing view before the new document activates, so reading the view yielded null and recorded
## nothing (Navigate Back did nothing). See `test_records_leaving_location_across_a_switch`.

func _tracker() -> NavigationTracker:
	return NavigationTracker.new()


func test_no_history_until_a_second_document_activates() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)
	assert_false(nav.can_go_back())
	assert_null(nav.back())


## The core regression: activating b after a must leave a recoverable "back" entry for a — with no
## reference to any view, mirroring preview-tab replacement (a's view is gone by the time b activates).
func test_records_leaving_location_across_a_switch() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i(3, 1), false)
	nav.on_activated("res://b.gd", Vector2i.ZERO, false)
	assert_true(nav.can_go_back())
	var point := nav.back()
	assert_not_null(point)
	assert_eq(point.path, "res://a.gd")
	assert_eq(point.caret, Vector2i(3, 1))


func test_caret_moves_update_the_leaving_location() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)
	nav.on_caret_moved("res://a.gd", Vector2i(10, 4))  # user moved the caret in a
	nav.on_activated("res://b.gd", Vector2i.ZERO, false)
	assert_eq(nav.back().caret, Vector2i(10, 4))  # the updated caret was recorded, not (0,0)


func test_caret_move_for_non_active_document_is_ignored() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i(1, 1), false)
	nav.on_caret_moved("res://other.gd", Vector2i(9, 9))  # not the active doc
	nav.on_activated("res://b.gd", Vector2i.ZERO, false)
	assert_eq(nav.back().caret, Vector2i(1, 1))


func test_suppressed_activation_does_not_record() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)
	nav.on_activated("res://b.gd", Vector2i.ZERO, true)  # e.g. session restore / history jump
	assert_false(nav.can_go_back())


func test_back_then_forward_round_trips() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)
	nav.on_activated("res://b.gd", Vector2i(2, 2), false)
	var back_point := nav.back()
	assert_eq(back_point.path, "res://a.gd")
	# The jump itself re-activates a under suppression (mirrors _navigating_history).
	nav.on_activated("res://a.gd", back_point.caret, true)
	assert_true(nav.can_go_forward())
	var fwd := nav.forward()
	assert_eq(fwd.path, "res://b.gd")
	assert_eq(fwd.caret, Vector2i(2, 2))


func test_record_current_marks_for_same_file_jump() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i(5, 0), false)
	nav.record_current()  # F12 to a definition in the same file
	assert_true(nav.can_go_back())
	assert_eq(nav.back().path, "res://a.gd")


func test_reactivating_same_path_does_not_self_record() -> void:
	var nav := _tracker()
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)
	nav.on_activated("res://a.gd", Vector2i.ZERO, false)  # same doc — must not record a->a
	assert_false(nav.can_go_back())
