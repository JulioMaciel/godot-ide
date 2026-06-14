class_name StatusBar
extends PanelContainer
## Bottom bar: caret position, language, and LSP connection state.
## Pure presentation — driven by the shell via setters.

const _INTEL_READY := "Autocomplete: on"
const _INTEL_OFF := "Autocomplete: off"

var _position_label: Label
var _language_label: Label
var _intel_label: Label

func _ready() -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = ThemeProvider.SURFACE
	background.content_margin_left = 8
	background.content_margin_right = 8
	background.content_margin_top = 2
	background.content_margin_bottom = 2
	add_theme_stylebox_override(&"panel", background)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	add_child(row)

	_position_label = _make_label("Ln 1, Col 1")
	row.add_child(_position_label)

	_language_label = _make_label("GDScript")
	row.add_child(_language_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_intel_label = _make_label(_INTEL_OFF)
	row.add_child(_intel_label)

func set_caret_position(line: int, column: int) -> void:
	_position_label.text = "Ln %d, Col %d" % [line + 1, column + 1]

func set_intel_ready(ready: bool) -> void:
	_intel_label.text = _INTEL_READY if ready else _INTEL_OFF
	var color := ThemeProvider.STRING if ready else ThemeProvider.FG_DIM
	_intel_label.add_theme_color_override(&"font_color", color)

func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	return label
