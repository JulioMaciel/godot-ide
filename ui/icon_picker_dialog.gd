class_name IconPickerDialog
extends PopupWindow
## Modal for choosing a file's emoji icon. A large scrollable, categorized grid of emoji to click, plus
## a field to type or paste any emoji (e.g. via Win+. ). Presentation only: emits `submitted(icon)` with
## the chosen string (the shell stores it). Removing an icon is a separate context-menu action.

signal submitted(icon: String)

## Curated, code-relevant emoji grouped into labelled sections (the "default ones accepted on most web
## textfields"). Kept to broadly-rendering single-glyph emoji. Each entry is [section_name, emoji-list].
const CATEGORIES: Array[Array] = [
	["Files & Docs", ["📄", "📝", "📃", "📑", "📰", "🗂️", "📁", "📂", "🗃️", "📋", "🧾", "📒", "📔", "📕", "📗", "📘", "📙", "📚"]],
	["Code & Tools", ["⚙️", "🔧", "🔨", "🛠️", "🧰", "🔩", "🪛", "🧪", "🧬", "🔬", "🔭", "🔌", "🖥️", "⌨️", "🖱️", "💾", "💿", "🗜️", "🧮"]],
	["Status & Symbols", ["✅", "❌", "⚠️", "⛔", "🚫", "❓", "❗", "ℹ️", "🔒", "🔓", "🔑", "🏁", "🚩", "📌", "📍", "🔗", "♻️", "🆕", "🆗", "🔅"]],
	["Ideas & Highlights", ["🚀", "🔥", "⭐", "🌟", "✨", "💡", "🎯", "🏆", "🥇", "💎", "👑", "🎉", "🎁", "🔔", "📢", "⚡", "💥", "❤️", "💙", "💚"]],
	["Games & Media", ["🎮", "🕹️", "🎲", "🧩", "🎨", "🖌️", "🖼️", "🎵", "🎬", "📷", "🎥", "🎤", "🎧", "🃏", "♟️", "🎰", "🎳", "🏹"]],
	["Nature & Sky", ["🌐", "🌍", "🌎", "🌏", "🪐", "☀️", "🌙", "🌌", "☁️", "🌈", "💧", "🌊", "🌱", "🌿", "🍀", "🌳", "🌵", "🔆"]],
	["Creatures & Faces", ["🤖", "👾", "👽", "💀", "☠️", "👻", "🎃", "🐛", "🐞", "🦋", "🐱", "🐶", "🦊", "🦄", "🐉", "🦖", "🦕", "👁️"]],
	["Objects & Misc", ["📦", "🧱", "⏰", "⏳", "📅", "📎", "🖇️", "✂️", "🧭", "🗺️", "🧠", "💬", "💭", "🗨️", "🛡️", "⚔️", "🪄", "🎚️"]],
]
const _GRID_COLUMNS := 10
const _MAX_LEN := 8        # cap a pasted string so a stray paste can't become a giant title
const _EMOJI_FONT_SIZE := 24
const _EMOJI_BUTTON_MIN := Vector2(46, 46)

var _field: LineEdit

func _ready() -> void:
	# wrap_controls would size the window to the (now tall) grid's minimum height and spill past the
	# screen — keep an explicit clamped size (see open()) and scroll the grid within it, like ColorPickerDialog.
	min_size = Vector2i(420, 320)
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
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	margin.add_child(box)

	var prompt := Label.new()
	prompt.text = "Click an emoji, or type/paste one below:"
	prompt.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	box.add_child(prompt)

	# The categorized grid can be much taller than the dialog; a ScrollContainer caps it — the grid
	# scrolls while the field + buttons row below stay pinned and visible.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)

	var sections := VBoxContainer.new()
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_theme_constant_override(&"separation", 6)
	scroll.add_child(sections)
	for category in CATEGORIES:
		_add_section(sections, category[0], category[1])

	_field = LineEdit.new()
	_field.placeholder_text = "Type or paste an emoji…"
	_field.add_theme_font_size_override(&"font_size", _EMOJI_FONT_SIZE)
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

## One labelled section: a dim header + a grid of large emoji buttons.
func _add_section(parent: VBoxContainer, title_text: String, emojis: Array) -> void:
	var header := Label.new()
	header.text = title_text
	header.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	parent.add_child(header)
	var grid := GridContainer.new()
	grid.columns = _GRID_COLUMNS
	parent.add_child(grid)
	for emoji: String in emojis:
		var button := Button.new()
		button.text = emoji
		button.flat = true
		button.custom_minimum_size = _EMOJI_BUTTON_MIN
		button.add_theme_font_size_override(&"font_size", _EMOJI_FONT_SIZE)
		button.pressed.connect(_on_palette_pressed.bind(emoji))
		grid.add_child(button)

func open(title_text: String, prompt_text: String, prefill: String) -> void:
	title = title_text
	_field.text = prefill
	# Clamp to the app window so the dialog (and its OK/Cancel row) can never spill past the screen edge.
	var bounds := get_tree().root.size
	var desired := Vector2i(560, 640)
	desired.x = clampi(desired.x, min_size.x, maxi(min_size.x, bounds.x - 24))
	desired.y = clampi(desired.y, min_size.y, maxi(min_size.y, bounds.y - 24))
	popup_centered(desired)
	_field.grab_focus()
	_field.select_all()

## A palette click fills the field (preview) without committing — OK / Enter confirms.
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
