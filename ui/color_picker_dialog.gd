class_name ColorPickerDialog
extends PopupWindow
## Small dark modal wrapping a ColorPicker, used to pick a syntax-colour override. Presentation only:
## emits `picked` on Apply; the shell stores it + rebuilds highlighters.

signal picked(color: Color)

var _picker: ColorPicker
var _prompt: Label

func _ready() -> void:
	# wrap_controls would size the window to the ColorPicker's (large) minimum height, stretching the
	# dialog past the app's bottom edge and hiding the Apply/Cancel row. Keep an explicit, clamped size
	# instead (see open()) and let the picker scroll within it.
	min_size = Vector2i(320, 300)
	wrap_controls = false
	visible = false
	close_requested.connect(hide)

	var background := ColorRect.new()
	background.color = ThemeProvider.SURFACE
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	margin.add_child(box)

	_prompt = Label.new()
	_prompt.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_prompt)

	# The picker can be taller than the dialog; a ScrollContainer caps it — the picker scrolls inside
	# the dialog while the buttons row below stays pinned and visible.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	_picker = ColorPicker.new()
	_picker.edit_alpha = false
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_picker)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", 6)
	box.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)
	var apply := Button.new()
	apply.text = "Apply"
	apply.pressed.connect(_apply)
	buttons.add_child(apply)

func open(title_text: String, prompt_text: String, initial: Color) -> void:
	title = title_text
	_prompt.text = prompt_text
	_picker.color = initial
	# Clamp to the app window so the dialog (and its Apply/Cancel row) can never spill past the bottom edge.
	var bounds := get_tree().root.size
	var desired := Vector2i(340, 540)
	desired.x = clampi(desired.x, min_size.x, maxi(min_size.x, bounds.x - 24))
	desired.y = clampi(desired.y, min_size.y, maxi(min_size.y, bounds.y - 24))
	popup_centered(desired)

func _apply() -> void:
	var color := _picker.color
	hide()
	picked.emit(color)
