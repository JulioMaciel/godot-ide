extends "res://tests/framework/node_test_case.gd"
## Covers TabStrip's class-colour swatch icons — the per-tab colour cue (TabBar can't tint the title
## text, so a file's class colour shows as a small leading icon; no class_name -> no icon).

var _strip: TabStrip


func before_test() -> void:
	super.before_test()
	_strip = TabStrip.new()
	_mount(_strip)


func test_class_file_tab_gets_swatch_icon() -> void:
	_strip.set_color_resolver(func(path: String) -> Color:
		return Color(1, 0, 0) if path == "res://creature.gd" else Color(0, 0, 0, 0))
	_strip.add_document(EditorDocument.new("res://creature.gd", ""))
	_strip.add_document(EditorDocument.new("res://plain.gd", ""))
	assert_not_null(_strip.get_tab_icon(0))  # declares a class_name -> coloured swatch
	assert_null(_strip.get_tab_icon(1))      # no class_name -> no icon


func test_refresh_icons_picks_up_new_colour() -> void:
	_strip.set_color_resolver(func(_path: String) -> Color: return Color(0, 0, 0, 0))
	_strip.add_document(EditorDocument.new("res://a.gd", ""))
	assert_null(_strip.get_tab_icon(0))
	_strip.set_color_resolver(func(_path: String) -> Color: return Color(0, 1, 0))
	_strip.refresh_icons()
	assert_not_null(_strip.get_tab_icon(0))


func test_no_resolver_leaves_tabs_iconless() -> void:
	_strip.add_document(EditorDocument.new("res://a.gd", ""))
	assert_null(_strip.get_tab_icon(0))


# --- Emoji icon + per-file label mode (Settings-backed; node_test_case isolates the config) ---

func test_tab_font_is_enlarged() -> void:
	# Tab titles render larger than the editor body so the emoji icon (part of the title) reads clearly.
	assert_eq(_strip.get_theme_font_size(&"font_size"), TabStrip.TAB_FONT_SIZE)


func test_tab_title_is_name_only_by_default() -> void:
	_strip.add_document(EditorDocument.new("res://player_controller.gd", ""))
	assert_eq(_strip.get_tab_title(0), "player_controller")  # no icon -> BOTH shows just the name


func test_refresh_title_picks_up_a_new_icon() -> void:
	var doc := EditorDocument.new("res://player_controller.gd", "")
	_strip.add_document(doc)
	FileIconStore.set_icon(doc.path, "🎮")
	_strip.refresh_title(doc)
	assert_eq(_strip.get_tab_title(0), "🎮 player_controller")  # default mode = BOTH


func test_refresh_title_honours_icon_short_mode() -> void:
	var doc := EditorDocument.new("res://player_controller.gd", "")
	_strip.add_document(doc)
	FileIconStore.set_icon(doc.path, "🎮")
	TabLabelModeStore.set_mode(doc.path, TabLabelFormatter.Mode.ICON_SHORT)
	_strip.refresh_title(doc)
	assert_eq(_strip.get_tab_title(0), "🎮 pc")
