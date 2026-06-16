class_name DocsOverlay
extends PanelContainer
## Documentation panel listing every IDE feature with a short example (Alt+Home to show, Esc to hide).
## Built from DocsCatalog. The header carries dock buttons (overlay / right / down) + close — this
## panel only emits the chosen placement; the shell does the actual docking. Presentation only.

enum Dock { OVERLAY, RIGHT, DOWN }

signal dock_requested(mode: Dock)
signal close_requested

func _ready() -> void:
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	add_theme_stylebox_override(&"panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 12)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_top", 8)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 8)
	margin.add_child(vbox)
	vbox.add_child(_build_header())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override(&"separation", 12)
	scroll.add_child(content)
	_populate(content)

# --- Header -----------------------------------------------------------------

func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	var title := Label.new()
	title.text = "IDE Features"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override(&"font_color", ThemeProvider.ACCENT)
	title.add_theme_font_size_override(&"font_size", 17)
	row.add_child(title)
	row.add_child(_dock_button("Overlay", Dock.OVERLAY))
	row.add_child(_dock_button("Dock →", Dock.RIGHT))
	row.add_child(_dock_button("Dock ↓", Dock.DOWN))
	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Hide (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(close)
	return row

func _dock_button(label: String, mode: Dock) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: dock_requested.emit(mode))
	return button

# --- Content ----------------------------------------------------------------

func _populate(content: VBoxContainer) -> void:
	var current_section := ""
	for entry in DocsCatalog.entries():
		if entry.section != current_section:
			current_section = entry.section
			content.add_child(_section_header(current_section))
		content.add_child(_entry_block(entry))

func _section_header(text: String) -> Control:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", ThemeProvider.TYPE)
	label.add_theme_font_size_override(&"font_size", 15)
	return label

func _entry_block(entry: DocEntry) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 3)
	var title := Label.new()
	title.text = entry.title
	title.add_theme_color_override(&"font_color", ThemeProvider.FUNCTION)
	box.add_child(title)
	var desc := Label.new()
	desc.text = entry.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.add_theme_color_override(&"font_color", ThemeProvider.FG)
	box.add_child(desc)
	box.add_child(_code_block(entry.example))
	return box

func _code_block(text: String) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.PANEL
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override(&"panel", style)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", ThemeProvider.STRING)
	panel.add_child(label)
	return panel
