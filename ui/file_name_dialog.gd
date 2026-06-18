class_name FileNameDialog
extends PopupWindow
## Small modal prompting for a file base name (no extension/slashes), reused for Rename and New File.
## Presentation only: validates the name and emits `submitted`; the shell appends `.gd` and acts.

signal submitted(name: String)

static var _re_name := RegEx.create_from_string("^[A-Za-z_]\\w*$")

var _field: LineEdit
var _prompt: Label

func _ready() -> void:
	min_size = Vector2i(360, 140)
	wrap_controls = true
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
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	margin.add_child(box)

	_prompt = Label.new()
	_prompt.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_prompt)

	_field = LineEdit.new()
	_field.text_submitted.connect(func(_t: String) -> void: _confirm())
	box.add_child(_field)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", 6)
	box.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)
	var ok := Button.new()
	ok.text = "OK"
	ok.pressed.connect(_confirm)
	buttons.add_child(ok)

func open(title_text: String, prompt_text: String, prefill: String) -> void:
	title = title_text
	_prompt.text = prompt_text
	_field.text = prefill
	popup_centered(Vector2i(380, 150))
	_field.grab_focus()
	_field.select_all()

func _confirm() -> void:
	var name := _field.text.strip_edges()
	if _re_name.search(name) == null:
		hide()
		return
	hide()
	submitted.emit(name)
