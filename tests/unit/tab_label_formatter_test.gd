extends "res://tests/framework/test_case.gd"
## Covers TabLabelFormatter — the pure tab-title composer (icon + name per label mode, with pin/modified
## markers) and its snake_case/case-boundary `initials` helper. No Settings/UI dependency.


func test_name_mode_ignores_icon() -> void:
	assert_eq(TabLabelFormatter.compose("player", "🎮", TabLabelFormatter.Mode.NAME, false, false), "player")


func test_icon_mode_shows_only_icon() -> void:
	assert_eq(TabLabelFormatter.compose("player", "🎮", TabLabelFormatter.Mode.ICON, false, false), "🎮")


func test_icon_mode_falls_back_to_name_without_icon() -> void:
	assert_eq(TabLabelFormatter.compose("player", "", TabLabelFormatter.Mode.ICON, false, false), "player")


func test_both_mode_shows_icon_and_name() -> void:
	assert_eq(TabLabelFormatter.compose("player", "🎮", TabLabelFormatter.Mode.BOTH, false, false), "🎮 player")


func test_both_mode_without_icon_is_name_only() -> void:
	assert_eq(TabLabelFormatter.compose("player", "", TabLabelFormatter.Mode.BOTH, false, false), "player")


func test_icon_short_mode_uses_initials() -> void:
	assert_eq(TabLabelFormatter.compose("player_controller", "🎮", TabLabelFormatter.Mode.ICON_SHORT, false, false), "🎮 pc")


func test_icon_short_mode_falls_back_to_name_without_icon() -> void:
	assert_eq(TabLabelFormatter.compose("player_controller", "", TabLabelFormatter.Mode.ICON_SHORT, false, false), "player_controller")


func test_pinned_prepends_marker() -> void:
	assert_eq(TabLabelFormatter.compose("player", "", TabLabelFormatter.Mode.NAME, true, false), "📌 player")


func test_modified_prepends_marker_outermost() -> void:
	# Modified marker wraps the pin marker (matches the pre-refactor ordering).
	assert_eq(TabLabelFormatter.compose("player", "", TabLabelFormatter.Mode.NAME, true, true), "• 📌 player")


func test_modified_with_icon() -> void:
	assert_eq(TabLabelFormatter.compose("player", "🎮", TabLabelFormatter.Mode.BOTH, false, true), "• 🎮 player")


func test_initials_snake_case() -> void:
	assert_eq(TabLabelFormatter.initials("player_controller"), "pc")


func test_initials_camel_case() -> void:
	assert_eq(TabLabelFormatter.initials("EditorShell"), "es")


func test_initials_single_word() -> void:
	assert_eq(TabLabelFormatter.initials("main"), "m")


func test_initials_multiple_separators() -> void:
	assert_eq(TabLabelFormatter.initials("a_b_c"), "abc")
