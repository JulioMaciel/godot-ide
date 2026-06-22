class_name IconPickerDialog
extends PopupWindow
## Small modal for choosing a file's emoji icon. A grid of common code-relevant emoji to click, plus a
## field to type or paste any emoji (e.g. via Win+. ). Presentation only: emits `submitted(icon)` with
## the chosen string (the shell stores it). Removing an icon is a separate context-menu action.

signal submitted(icon: String)

## Curated, code-relevant default set (the "default ones accepted on most web textfields" — emoji).
const PALETTE: PackedStringArray = [
	"📄", "📝", "🧩", "⚙️", "🎮", "🎨", "🚀", "🐛",
	"✅", "⭐", "🔥", "📦", "🗂️", "🎯", "💡", "🧠",
	"🔧", "🔌", "🌐", "🗃️", "🛡️", "🎵", "📊", "🧪",
]
const _GRID_COLUMNS := 8
const _MAX_LEN := 8  # cap a pasted string so a stray paste can't become a giant title

var _field: LineEdit
var _prompt: Label

func _ready() -> void:
	min_size = Vector2i(360, 200)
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

	var grid := GridContainer.new()
	grid.columns = _GRID_COLUMNS
	box.add_child(grid)
	for emoji in PALETTE:
		var button := Button.new()
		button.text = emoji
		button.flat = true
		button.pressed.connect(_on_palette_pressed.bind(emoji))
		grid.add_child(button)

	_field = LineEdit.new()
	_field.placeholder_text = "Type or paste an emoji…"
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
	popup_centered(Vector2i(380, 240))
	_field.grab_focus()
	_field.select_all()

## A palette click fills the field (live preview) without committing — OK confirms.
func _on_palette_pressed(emoji: String) -> void:
	_field.text = emoji
	_field.grab_focus()
	_field.caret_column = _field.text.length()

func _confirm() -> void:
	var icon := _field.text.strip_edges()
	if icon.length() > _MAX_LEN:
		icon = icon.substr(0, _MAX_LEN)
	hide()
	submitted.emit(icon)
