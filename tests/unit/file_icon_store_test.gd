extends "res://tests/framework/settings_test_case.gd"
## Covers FileIconStore — persists per-file emoji icons in Settings (file_tree section). Runs against an
## isolated temp Settings config.


func test_no_icon_initially() -> void:
	assert_false(FileIconStore.has_icon("res://a.gd"))
	assert_eq(FileIconStore.icon_of("res://a.gd"), "")


func test_set_and_get_icon() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	assert_true(FileIconStore.has_icon("res://a.gd"))
	assert_eq(FileIconStore.icon_of("res://a.gd"), "🎮")


func test_set_icon_only_affects_its_own_path() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	assert_false(FileIconStore.has_icon("res://b.gd"))


func test_clear_removes_icon() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	FileIconStore.clear("res://a.gd")
	assert_false(FileIconStore.has_icon("res://a.gd"))


func test_set_empty_icon_clears() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	FileIconStore.set_icon("res://a.gd", "")
	assert_false(FileIconStore.has_icon("res://a.gd"))


func test_rename_migrates_icon() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	FileIconStore.rename("res://a.gd", "res://b.gd")
	assert_false(FileIconStore.has_icon("res://a.gd"))
	assert_eq(FileIconStore.icon_of("res://b.gd"), "🎮")


func test_rename_unknown_path_is_noop() -> void:
	FileIconStore.rename("res://missing.gd", "res://b.gd")
	assert_false(FileIconStore.has_icon("res://b.gd"))


func test_icon_persists_across_reload() -> void:
	FileIconStore.set_icon("res://a.gd", "🎮")
	# A second read goes back through Settings (no in-memory cache) — proves it was written.
	assert_eq(FileIconStore.icon_of("res://a.gd"), "🎮")
	assert_ne(Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FILE_ICONS, ""), "")
