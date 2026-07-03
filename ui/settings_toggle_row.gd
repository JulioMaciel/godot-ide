class_name SettingsToggleRow
extends VBoxContainer
## One settings toggle: a header (optional disclosure arrow + label + CheckButton) plus a
## collapsed-by-default code-sample panel. The arrow only appears when
## SettingsToggleExamples has a sample for this key — not every toggle needs one.

## Shared label column width so toggle/number/button/shortcut rows all align consistently
## and the control sits close to the label instead of at the far edge of the panel.
const LABEL_MIN_WIDTH := 300.0

var _checkbox: CheckButton
var _disclosure: Button
var _body: Control
var _collapsed: bool = true

func _init(label: String, section: StringName, key: StringName, default_value: bool) -> void:
	add_theme_constant_override(&"separation", 2)
	var example := SettingsToggleExamples.example_for(key)
	_build_header(label, section, key, default_value, not example.is_empty())
	if not example.is_empty():
		_body = _code_block(example)
		_body.visible = false
		add_child(_body)

func _build_header(label: String, section: StringName, key: StringName, default_value: bool, has_example: bool) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 6)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if has_example:
		_disclosure = Button.new()
		_disclosure.text = "▸"
		_disclosure.tooltip_text = "Show a code sample"
		_disclosure.flat = true
		_disclosure.focus_mode = Control.FOCUS_NONE
		_disclosure.custom_minimum_size = Vector2(20, 0)
		_disclosure.pressed.connect(_on_disclosure_pressed)
		header.add_child(_disclosure)

	var text := Label.new()
	text.text = label
	text.add_theme_color_override(&"font_color", ThemeProvider.FG)
	text.custom_minimum_size = Vector2(LABEL_MIN_WIDTH, 0)
	header.add_child(text)

	_checkbox = CheckButton.new()
	_checkbox.focus_mode = Control.FOCUS_NONE
	_checkbox.button_pressed = Settings.get_bool(section, key, default_value)
	_checkbox.toggled.connect(func(on: bool) -> void: Settings.set_bool(section, key, on))
	header.add_child(_checkbox)

	add_child(header)

func _on_disclosure_pressed() -> void:
	set_collapsed(not _collapsed)

func set_collapsed(collapsed: bool) -> void:
	_collapsed = collapsed
	if _body != null:
		_body.visible = not collapsed
	if _disclosure != null:
		_disclosure.text = "▸" if collapsed else "▾"

func is_collapsed() -> bool:
	return _collapsed

func has_example() -> bool:
	return _disclosure != null

func get_checkbox() -> CheckButton:
	return _checkbox

func _code_block(text: String) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.PANEL
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override(&"panel", style)
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.add_theme_color_override(&"default_color", ThemeProvider.FG)
	rtl.text = CodeSampleHighlighter.to_bbcode(text)
	panel.add_child(rtl)
	return panel
