extends "res://tests/framework/test_case.gd"
## Covers SettingsToggleExamples: known toggle keys resolve a sample, unknown keys don't.

func test_example_for_known_key_returns_sample() -> void:
	assert_not_empty(SettingsToggleExamples.example_for(SettingsKeys.AUTOCOMPLETE_ENABLED))

func test_example_for_unknown_key_returns_empty() -> void:
	assert_eq(SettingsToggleExamples.example_for(&"not_a_real_setting_key"), "")
