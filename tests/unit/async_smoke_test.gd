extends "res://tests/framework/test_case.gd"
## Self-test for the runner's async support. If the runner does NOT actually await a coroutine
## test, the assertion below never runs before the failure check -> the zero-assertion guard
## reports FAIL. So a green here proves async tests really do wait.

var _deferred_ran := false


func test_runner_awaits_deferred_work() -> void:
	_deferred_ran = false
	_mark.call_deferred()           # runs at end of frame, not synchronously
	await _await_frames(1)          # pump one idle frame
	assert_true(_deferred_ran)      # only reachable/true if the runner awaited this coroutine


func _mark() -> void:
	_deferred_ran = true
