class_name ProblemsPanel
extends PanelContainer
## Lists diagnostics across visited files, docked at the bottom of the editor. Presentation
## only: the controller supplies the diagnostics, the shell opens the activated location.
## Rows are grouped one tree branch per file; each problem row is colored by severity.

signal problem_activated(file_path: String, line: int)
signal close_requested

var _summary: Label
var _tree: Tree

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(0, 180)
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.set_content_margin_all(6)
	style.border_color = ThemeProvider.OVERLAY
	style.border_width_top = 1
	add_theme_stylebox_override(&"panel", style)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	add_child(rows)
	rows.add_child(_build_header())

	_tree = Tree.new()
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_item_activated)
	rows.add_child(_tree)

func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	var title := Label.new()
	title.text = "Problems"
	title.add_theme_color_override(&"font_color", ThemeProvider.ACCENT)
	row.add_child(title)
	_summary = Label.new()
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.add_theme_color_override(&"font_color", ThemeProvider.FG_DIM)
	row.add_child(_summary)
	var close := Button.new()
	close.text = "x"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(close)
	return row

func _on_item_activated() -> void:
	var item := _tree.get_selected()
	if item == null:
		return
	var meta: Variant = item.get_metadata(0)
	if meta is Diagnostic:
		var diag: Diagnostic = meta
		problem_activated.emit(diag.file_path, diag.line)

# --- Driven by the shell ----------------------------------------------------

func open() -> void:
	visible = true

func close() -> void:
	visible = false

func toggle() -> void:
	visible = not visible

func is_open() -> bool:
	return visible

## Rebuilds the tree from the full diagnostics set, grouped by file and sorted by line.
func show_diagnostics(diagnostics: Array[Diagnostic]) -> void:
	_tree.clear()
	var root := _tree.create_item()
	var errors := 0
	var warnings := 0
	var by_file: Dictionary[String, Array] = {}
	for diag in diagnostics:
		if not by_file.has(diag.file_path):
			by_file[diag.file_path] = []
		by_file[diag.file_path].append(diag)
		if diag.is_error():
			errors += 1
		else:
			warnings += 1
	for path in by_file:
		var file_row := _tree.create_item(root)
		file_row.set_text(0, path.get_file())
		file_row.set_custom_color(0, ThemeProvider.TYPE)
		file_row.set_selectable(0, false)
		var diags: Array = by_file[path]
		diags.sort_custom(func(a: Diagnostic, b: Diagnostic) -> bool: return a.line < b.line)
		for d in diags:
			var diag: Diagnostic = d
			var child := _tree.create_item(file_row)
			child.set_text(0, "Ln %d:  %s" % [diag.line + 1, diag.message])
			child.set_custom_color(0, ThemeProvider.ERROR if diag.is_error() else ThemeProvider.WARNING)
			child.set_metadata(0, diag)
	_summary.text = _summary_text(errors, warnings)

func _summary_text(errors: int, warnings: int) -> String:
	if errors == 0 and warnings == 0:
		return "No problems"
	return "%d error%s, %d warning%s" % [errors, "" if errors == 1 else "s", warnings, "" if warnings == 1 else "s"]
