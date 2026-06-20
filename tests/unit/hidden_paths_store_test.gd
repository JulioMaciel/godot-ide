extends "res://tests/framework/settings_test_case.gd"
## Covers HiddenPathsStore — persists user-hidden tree paths in Settings (file_tree section).
## Runs against an isolated temp Settings config (see settings_test_case).


func test_starts_empty() -> void:
	assert_empty(HiddenPathsStore.hidden_paths())
	assert_false(HiddenPathsStore.is_hidden("res://a.gd"))


func test_hide_then_is_hidden() -> void:
	HiddenPathsStore.hide("res://a.gd")
	assert_true(HiddenPathsStore.is_hidden("res://a.gd"))
	assert_eq(HiddenPathsStore.hidden_paths(), ["res://a.gd"])


func test_hide_is_idempotent() -> void:
	HiddenPathsStore.hide("res://a.gd")
	HiddenPathsStore.hide("res://a.gd")
	assert_size(HiddenPathsStore.hidden_paths(), 1)


func test_unhide_removes() -> void:
	HiddenPathsStore.hide("res://a.gd")
	HiddenPathsStore.hide("res://b.gd")
	HiddenPathsStore.unhide("res://a.gd")
	assert_false(HiddenPathsStore.is_hidden("res://a.gd"))
	assert_true(HiddenPathsStore.is_hidden("res://b.gd"))
