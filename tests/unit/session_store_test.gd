extends "res://tests/framework/test_case.gd"
## Covers SessionStore — ConfigFile round-trip of the editing session. Uses an injected temp
## path (never the real user://session.cfg) and cleans it up after each test.

const _TMP_PATH := "user://gdide_session_test.cfg"


func after_test() -> void:
	if FileAccess.file_exists(_TMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_TMP_PATH))


func test_round_trips_open_files_active_and_carets() -> void:
	var carets := {"res://a.gd": Vector2i(3, 5)}
	var store := SessionStore.new(_TMP_PATH)
	store.save({}, PackedStringArray(["res://a.gd", "res://b.gd"]), "res://a.gd", carets)

	var reloaded := SessionStore.new(_TMP_PATH)
	reloaded.load_session()
	assert_eq(reloaded.open_files(), ["res://a.gd", "res://b.gd"])
	assert_eq(reloaded.active_file(), "res://a.gd")
	assert_eq(reloaded.caret_of("res://a.gd"), Vector2i(3, 5))


func test_layout_round_trip_and_has_layout() -> void:
	var layout := {SessionStore.LK_SPLIT: true, SessionStore.LK_HORIZONTAL: true}
	var store := SessionStore.new(_TMP_PATH)
	store.save(layout, PackedStringArray(), "", {})

	var reloaded := SessionStore.new(_TMP_PATH)
	reloaded.load_session()
	assert_true(reloaded.has_layout())
	assert_eq(reloaded.layout()[SessionStore.LK_SPLIT], true)


func test_missing_file_yields_empty_defaults() -> void:
	var store := SessionStore.new(_TMP_PATH)
	store.load_session()  # no file written
	assert_empty(store.open_files())
	assert_eq(store.active_file(), "")
	assert_false(store.has_layout())
