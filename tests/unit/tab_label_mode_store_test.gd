extends "res://tests/framework/settings_test_case.gd"
## Covers TabLabelModeStore — persists the per-file tab label mode in Settings (file_tree section).
## Runs against an isolated temp Settings config.


func test_default_mode_is_both() -> void:
	assert_eq(TabLabelModeStore.mode_of("res://a.gd"), TabLabelFormatter.Mode.BOTH)


func test_set_and_get_mode() -> void:
	TabLabelModeStore.set_mode("res://a.gd", TabLabelFormatter.Mode.ICON)
	assert_eq(TabLabelModeStore.mode_of("res://a.gd"), TabLabelFormatter.Mode.ICON)


func test_set_mode_only_affects_its_own_path() -> void:
	TabLabelModeStore.set_mode("res://a.gd", TabLabelFormatter.Mode.ICON_SHORT)
	assert_eq(TabLabelModeStore.mode_of("res://b.gd"), TabLabelFormatter.Mode.BOTH)


func test_clear_reverts_to_default() -> void:
	TabLabelModeStore.set_mode("res://a.gd", TabLabelFormatter.Mode.NAME)
	TabLabelModeStore.clear("res://a.gd")
	assert_eq(TabLabelModeStore.mode_of("res://a.gd"), TabLabelFormatter.Mode.BOTH)


func test_rename_migrates_mode() -> void:
	TabLabelModeStore.set_mode("res://a.gd", TabLabelFormatter.Mode.ICON)
	TabLabelModeStore.rename("res://a.gd", "res://b.gd")
	assert_eq(TabLabelModeStore.mode_of("res://a.gd"), TabLabelFormatter.Mode.BOTH)  # gone -> default
	assert_eq(TabLabelModeStore.mode_of("res://b.gd"), TabLabelFormatter.Mode.ICON)


func test_mode_persists_through_settings() -> void:
	TabLabelModeStore.set_mode("res://a.gd", TabLabelFormatter.Mode.ICON_SHORT)
	assert_eq(TabLabelModeStore.mode_of("res://a.gd"), TabLabelFormatter.Mode.ICON_SHORT)
	assert_ne(Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.TAB_LABEL_MODES, ""), "")
