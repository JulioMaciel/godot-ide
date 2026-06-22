class_name StrenumPanel
extends PanelContainer
## A dedicated, hideable dock for the project's string-enum files (one editable tab each, under
## strenum/). It hosts a single EditorGroup — the shell wires that group's views through the normal
## editor stack, so tabs are real editors with completion/diagnostics. Presentation only: the panel
## owns visibility + a collapse-to-header state and emits intents; the shell populates the group and
## persists order. Tabs are non-closable (the shell ignores close on this group) and reorderable.

signal close_requested
signal collapse_toggled(collapsed: bool)

var _body: Control          # holds the editor group; hidden when collapsed
var _collapse_button: Button
var _collapsed: bool = false

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(0, 240)
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	add_theme_stylebox_override(&"panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 0)
	add_child(vbox)
	vbox.add_child(_build_header())

	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_body)

## Mounts the shell-owned editor group into the panel body (filling it). Called once during build.
func mount(group: Control) -> void:
	group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(group)

# --- Header -----------------------------------------------------------------

func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 8)
	margin.add_theme_constant_override(&"margin_right", 6)
	margin.add_theme_constant_override(&"margin_top", 4)
	margin.add_theme_constant_override(&"margin_bottom", 4)
	margin.add_child(row)

	var title := Label.new()
	title.text = "String Enums"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override(&"font_color", ThemeProvider.ACCENT)
	title.add_theme_font_size_override(&"font_size", 15)
	row.add_child(title)

	_collapse_button = Button.new()
	_collapse_button.text = "▾"
	_collapse_button.tooltip_text = "Minimize / restore the panel body"
	_collapse_button.focus_mode = Control.FOCUS_NONE
	_collapse_button.pressed.connect(_on_collapse_pressed)
	row.add_child(_collapse_button)

	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Hide the strenum panel"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(close)
	return margin

# --- Visibility + collapse --------------------------------------------------

func open() -> void:
	visible = true

func close() -> void:
	visible = false

func toggle() -> void:
	visible = not visible

func is_open() -> bool:
	return visible

func _on_collapse_pressed() -> void:
	set_collapsed(not _collapsed)
	collapse_toggled.emit(_collapsed)

## Collapses the panel to its header (hides the editor body) or restores it.
func set_collapsed(collapsed: bool) -> void:
	_collapsed = collapsed
	if _body != null:
		_body.visible = not collapsed
	if _collapse_button != null:
		_collapse_button.text = "▸" if collapsed else "▾"
	# When collapsed the panel shrinks to its header; when open it reclaims its body height.
	custom_minimum_size = Vector2(0, 0) if collapsed else Vector2(0, 240)

func is_collapsed() -> bool:
	return _collapsed
