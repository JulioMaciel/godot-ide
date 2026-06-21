extends "res://tests/framework/settings_test_case.gd"
## Covers FolderColorStore — persists user folder-colour overrides in Settings (file_tree section)
## plus the transient (non-persisted) live-preview layer. Runs against an isolated temp Settings config.


func after_test() -> void:
	FolderColorStore.clear_preview()  # static state must not leak between tests
	super.after_test()


func test_no_override_initially() -> void:
	assert_false(FolderColorStore.has_color("res://a"))
	assert_eq(FolderColorStore.color_of("res://a"), Color.WHITE)


func test_set_and_get_color() -> void:
	var color := Color(0.2, 0.6, 1.0)
	FolderColorStore.set_color("res://a", color)
	assert_true(FolderColorStore.has_color("res://a"))
	assert_eq(FolderColorStore.color_of("res://a"), color)


func test_set_color_only_affects_its_own_path() -> void:
	FolderColorStore.set_color("res://a", Color(0.2, 0.6, 1.0))
	assert_false(FolderColorStore.has_color("res://b"))


func test_clear_removes_override() -> void:
	FolderColorStore.set_color("res://a", Color(0.2, 0.6, 1.0))
	FolderColorStore.clear("res://a")
	assert_false(FolderColorStore.has_color("res://a"))
	assert_eq(FolderColorStore.color_of("res://a"), Color.WHITE)


func test_preview_reports_as_override() -> void:
	var preview := Color(1.0, 0.0, 0.0)
	assert_false(FolderColorStore.has_color("res://a"))
	FolderColorStore.set_preview("res://a", preview)
	assert_true(FolderColorStore.has_color("res://a"))
	assert_eq(FolderColorStore.color_of("res://a"), preview)


func test_preview_does_not_persist() -> void:
	FolderColorStore.set_preview("res://a", Color(1.0, 0.0, 0.0))
	# The persisted store was never written — the override is transient only.
	assert_false(FolderColorStore.has_color("res://b"))
	assert_eq(Settings.get_string(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.FOLDER_COLORS, ""), "")


func test_clear_preview_rolls_back_to_persisted() -> void:
	var persisted := Color(0.2, 0.6, 1.0)
	FolderColorStore.set_color("res://a", persisted)       # persisted override
	FolderColorStore.set_preview("res://a", Color(1, 0, 0)) # live preview on top
	assert_eq(FolderColorStore.color_of("res://a"), Color(1, 0, 0))
	FolderColorStore.clear_preview()                        # cancel -> rollback
	assert_true(FolderColorStore.has_color("res://a"))
	assert_eq(FolderColorStore.color_of("res://a"), persisted)


func test_preview_only_affects_its_own_path() -> void:
	FolderColorStore.set_preview("res://a", Color(0, 1, 0))
	assert_true(FolderColorStore.has_color("res://a"))
	assert_false(FolderColorStore.has_color("res://b"))
