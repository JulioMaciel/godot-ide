class_name FindBar
extends PanelContainer
## Find/replace bar overlaid at the top of the editor. Pure presentation: it emits intents
## and exposes the current query/flags; the FindController drives the active document.

signal search_changed
signal find_next
signal find_prev
signal replace_one
signal replace_all
signal close_requested

var _query: LineEdit
var _replace: LineEdit
var _match_label: Label
var _case_btn: Button
var _word_btn: Button

func _ready() -> void:
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.set_content_margin_all(6)
	style.border_color = ThemeProvider.OVERLAY
	style.border_width_bottom = 1
	add_theme_stylebox_override(&"panel", style)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	add_child(rows)
	rows.add_child(_build_find_row())
	rows.add_child(_build_replace_row())

func _build_find_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	_query = LineEdit.new()
	_query.placeholder_text = "Find"
	_query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_query.text_changed.connect(func(_t: String) -> void: search_changed.emit())
	_query.gui_input.connect(_on_query_input)
	row.add_child(_query)

	_match_label = Label.new()
	_match_label.custom_minimum_size = Vector2(70, 0)
	_match_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_label.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	row.add_child(_match_label)

	_case_btn = _toggle("Aa", "Match case")
	row.add_child(_case_btn)
	_word_btn = _toggle("W", "Whole word")
	row.add_child(_word_btn)
	row.add_child(_make_btn("<", "Previous (Shift+Enter)", func() -> void: find_prev.emit()))
	row.add_child(_make_btn(">", "Next (Enter)", func() -> void: find_next.emit()))
	row.add_child(_make_btn("x", "Close (Esc)", func() -> void: close_requested.emit()))
	return row

func _build_replace_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	_replace = LineEdit.new()
	_replace.placeholder_text = "Replace"
	_replace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replace.gui_input.connect(_on_query_input)
	row.add_child(_replace)
	row.add_child(_make_btn("Replace", "Replace current", func() -> void: replace_one.emit()))
	row.add_child(_make_btn("Replace All", "Replace all", func() -> void: replace_all.emit()))
	return row

func _toggle(label: String, tip: String) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.toggled.connect(func(_on: bool) -> void: search_changed.emit())
	return b

func _make_btn(label: String, tip: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_pressed)
	return b

func _on_query_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	var key := event as InputEventKey
	match key.keycode:
		KEY_ESCAPE:
			close_requested.emit()
			accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			if key.shift_pressed:
				find_prev.emit()
			else:
				find_next.emit()
			accept_event()

# --- Driven by the controller ----------------------------------------------

func open(prefill: String) -> void:
	visible = true
	if not prefill.is_empty():
		_query.text = prefill
	_query.grab_focus()
	_query.select_all()
	search_changed.emit()

func close() -> void:
	visible = false

func is_open() -> bool:
	return visible

func set_match_text(current: int, total: int) -> void:
	_match_label.text = "%d / %d" % [current, total] if total > 0 else "No results"

func query() -> String:
	return _query.text

func replacement() -> String:
	return _replace.text

func match_case() -> bool:
	return _case_btn.button_pressed

func whole_word() -> bool:
	return _word_btn.button_pressed
