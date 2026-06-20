extends "res://tests/framework/node_test_case.gd"
## Covers AutoSaveController — the debounce timer is (re)started only while auto-save is enabled,
## and its timeout emits save_due. (Settings isolated; the timer signal is fired directly so the
## test needn't wait out the 1.5s debounce.)

var _saved := false


func test_request_starts_timer_when_enabled() -> void:
	# Default (empty isolated config) -> auto-save on.
	var ctrl: AutoSaveController = _mount(AutoSaveController.new())
	ctrl.request()
	assert_false(ctrl._timer.is_stopped())  # running


func test_request_does_not_start_timer_when_disabled() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, false)
	var ctrl: AutoSaveController = _mount(AutoSaveController.new())
	ctrl.request()
	assert_true(ctrl._timer.is_stopped())  # not started


func test_timeout_emits_save_due() -> void:
	var ctrl: AutoSaveController = _mount(AutoSaveController.new())
	ctrl.save_due.connect(func() -> void: _saved = true)
	ctrl._timer.timeout.emit()  # simulate the debounce elapsing
	assert_true(_saved)
