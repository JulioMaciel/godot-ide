class_name SearchPanel
extends PanelContainer
## Project-wide search results, docked at the bottom of the editor. Presentation only:
## emits a search intent + the activated result; the controller runs the scan and the
## shell opens the file. Results are grouped under one tree row per file.

signal search_submitted
signal result_activated(path: String, line: int, column: int)
signal close_requested

var _query: LineEdit
var _case_btn: Button
var _word_btn: Button
var _summary: Label
var _tree: Tree

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(0, 200)
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.set_content_margin_all(6)
	style.border_color = ThemeProvider.OVERLAY
	style.border_width_top = 1
	add_theme_stylebox_override(&"panel", style)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	add_child(rows)
	rows.add_child(_build_query_row())

	_tree = Tree.new()
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_item_activated)
	rows.add_child(_tree)

func _build_query_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	_query = LineEdit.new()
	_query.placeholder_text = "Find in project"
	_query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_query.text_submitted.connect(func(_t: String) -> void: search_submitted.emit())
	_query.gui_input.connect(_on_query_input)
	row.add_child(_query)
	_case_btn = _toggle("Aa", "Match case")
	row.add_child(_case_btn)
	_word_btn = _toggle("W", "Whole word")
	row.add_child(_word_btn)
	_summary = Label.new()
	_summary.custom_minimum_size = Vector2(150, 0)
	_summary.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	row.add_child(_summary)
	var close := Button.new()
	close.text = "x"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(close)
	return row

func _toggle(label: String, tip: String) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.toggled.connect(func(_on: bool) -> void: search_submitted.emit())
	return b

func _on_query_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_requested.emit()
		accept_event()

func _on_item_activated() -> void:
	var item := _tree.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if meta is SearchMatch:
		var hit: SearchMatch = meta
		result_activated.emit(hit.path, hit.line, hit.column)

# --- Driven by the controller ----------------------------------------------

func open() -> void:
	visible = true
	_query.grab_focus()
	_query.select_all()

func close() -> void:
	visible = false

func is_open() -> bool:
	return visible

func query() -> String:
	return _query.text

func match_case() -> bool:
	return _case_btn.button_pressed

func whole_word() -> bool:
	return _word_btn.button_pressed

## Rebuilds the results tree, grouped by file.
func show_results(matches: Array[SearchMatch]) -> void:
	_tree.clear()
	var root := _tree.create_item()
	var files: Dictionary[String, int] = {}
	var current_file: TreeItem = null
	var current_path := ""
	for hit in matches:
		if hit.path != current_path:
			current_path = hit.path
			files[current_path] = 1
			current_file = _tree.create_item(root)
			current_file.set_text(0, current_path.get_file())
			current_file.set_custom_color(0, ThemeProvider.TYPE)
			current_file.set_selectable(0, false)
		else:
			files[current_path] += 1
		var child := _tree.create_item(current_file)
		child.set_text(0, "%d:  %s" % [hit.line + 1, hit.preview])
		child.set_metadata(0, hit)
	_summary.text = "%d in %d files" % [matches.size(), files.size()] if not matches.is_empty() else "No results"
