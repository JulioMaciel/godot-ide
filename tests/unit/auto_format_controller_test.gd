extends "res://tests/framework/node_test_case.gd"
## Covers AutoFormatController — the debounce timer is (re)started only while auto-spacing is
## enabled, and its timeout emits format_due. (Same approach as AutoSaveController.)

var _formatted := false


func test_request_starts_timer_when_enabled() -> void:
	var ctrl: AutoFormatController = _mount(AutoFormatController.new())
	ctrl.request()
	assert_false(ctrl._timer.is_stopped())


func test_request_does_not_start_timer_when_disabled() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SPACE, false)
	var ctrl: AutoFormatController = _mount(AutoFormatController.new())
	ctrl.request()
	assert_true(ctrl._timer.is_stopped())


func test_timeout_emits_format_due() -> void:
	var ctrl: AutoFormatController = _mount(AutoFormatController.new())
	ctrl.format_due.connect(func() -> void: _formatted = true)
	ctrl._timer.timeout.emit()
	assert_true(_formatted)
