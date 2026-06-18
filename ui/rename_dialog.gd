class_name RenameDialog
extends PopupWindow
## Small modal to rename the symbol under the caret. Presentation only: validates the new
## identifier and emits `rename_confirmed`; the shell decides the scope + applies it.

signal rename_confirmed(new_name: String)

static var _re_identifier := RegEx.create_from_string("^[A-Za-z_]\\w*$")

var _field: LineEdit
var _scope_label: Label
var _old_name: String = ""

func _ready() -> void:
	title = "Rename"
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

	_scope_label = Label.new()
	_scope_label.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	_scope_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_scope_label)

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
	ok.text = "Rename"
	ok.pressed.connect(_confirm)
	buttons.add_child(ok)

func open(old_name: String, scope_text: String) -> void:
	_old_name = old_name
	_scope_label.text = scope_text
	_field.text = old_name
	popup_centered(Vector2i(380, 150))
	_field.grab_focus()
	_field.select_all()

func _confirm() -> void:
	var new_name := _field.text.strip_edges()
	if new_name == _old_name or _re_identifier.search(new_name) == null:
		hide()
		return
	hide()
	rename_confirmed.emit(new_name)
