extends "res://tests/framework/node_test_case.gd"
## Covers SettingsToggleRow: disclosure only appears when an example exists, toggling it flips
## the body's visibility, and the CheckButton still reads/writes through Settings.

func test_row_with_example_has_disclosure_that_expands_body() -> void:
	var row: SettingsToggleRow = _mount(SettingsToggleRow.new(
		"Autocomplete", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTOCOMPLETE_ENABLED, true))
	assert_true(row.has_example())
	assert_true(row.is_collapsed())
	row.set_collapsed(false)
	assert_false(row.is_collapsed())

func test_row_without_example_has_no_disclosure() -> void:
	var row: SettingsToggleRow = _mount(SettingsToggleRow.new(
		"Debug logging", SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	assert_false(row.has_example())

func test_checkbox_reads_and_writes_setting() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, false)
	var row: SettingsToggleRow = _mount(SettingsToggleRow.new(
		"Auto-save", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, true))
	assert_false(row.get_checkbox().button_pressed)
	row.get_checkbox().button_pressed = true
	assert_true(Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, false))
