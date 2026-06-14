class_name CodeEditorView
extends CodeEdit
## A CodeEdit bound to one EditorDocument. Emits high-level intents; LSP-agnostic.
## One instance per open document; the shell shows the active one.

signal text_edited(doc: EditorDocument)
signal completion_requested(doc: EditorDocument, line: int, column: int)
signal caret_moved(doc: EditorDocument, line: int, column: int)

var document: EditorDocument

var _suppress_text_signal: bool = false

# Function-declaration contexts: name being typed (suppress completion), a complete
# name (space -> `()`), and a parameter name being typed before any `:`.
static var _re_func_name_typing := RegEx.create_from_string("^\\s*func\\s+\\w*$")
static var _re_func_name_done := RegEx.create_from_string("^\\s*func\\s+\\w+$")
static var _re_func_param_name := RegEx.create_from_string("^\\s*func\\s+\\w+\\s*\\([^):]*$")

func _ready() -> void:
	text_changed.connect(_on_text_changed)
	caret_changed.connect(_on_caret_changed)
	code_completion_requested.connect(_on_code_completion_requested)

## Attaches a document and configures appearance/behaviour. Setting the initial
## text must not be reported as a user edit, so the change signal is suppressed.
func bind_document(p_document: EditorDocument, highlighter: CodeHighlighter, tab_size: int) -> void:
	document = p_document
	_configure(highlighter, tab_size)
	_suppress_text_signal = true
	text = document.text
	_suppress_text_signal = false

func _configure(highlighter: CodeHighlighter, tab_size: int) -> void:
	syntax_highlighter = highlighter
	indent_size = tab_size
	indent_use_spaces = false
	indent_automatic = true
	auto_brace_completion_enabled = true
	code_completion_enabled = true
	# Chars that open an empty-word popup (CodeEdit only shows an empty-word popup
	# when the char before the caret is one of these): member `.`, type hint `:`,
	# assignment `=`, call `(`.
	code_completion_prefixes = PackedStringArray([".", ":", "=", "("])
	gutters_draw_line_numbers = true
	# Set anchors AND offsets so the view fills the host immediately, regardless of
	# when it is added (set_anchors_preset alone leaves offsets, yielding 0x0 size
	# when no later layout pass runs — e.g. opening a file while the app is idle).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background := StyleBoxFlat.new()
	background.bg_color = ThemeProvider.PANEL
	add_theme_stylebox_override(&"normal", background)
	add_theme_color_override(&"font_color", ThemeProvider.FG)
	add_theme_color_override(&"caret_color", ThemeProvider.FG)
	add_theme_color_override(&"selection_color", ThemeProvider.SELECTION)
	add_theme_color_override(&"current_line_color", ThemeProvider.CURRENT_LINE)
	add_theme_color_override(&"line_number_color", ThemeProvider.FG_DIM)

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed:
		return
	if key.ctrl_pressed and key.keycode == KEY_SPACE:
		DebugLog.line("[ctrl-space] force completion")
		_force_completion()
		accept_event()
	elif key.unicode == 46 and get_code_completion_selected_index() >= 0:
		# Rider behaviour: typing '.' accepts the highlighted option, adds the dot,
		# then re-suggests for the chosen type (driven by as-you-type).
		DebugLog.line("[dot-accept] confirm selected + '.'")
		confirm_code_completion()
		insert_text_at_caret(".")
		accept_event()

## Forces a completion popup even with an empty word. CodeEdit needs the char
## before the caret to be a completion prefix, so temporarily add it (the request
## is synchronous, so prefixes are restored immediately after).
func _force_completion() -> void:
	var caret_col := get_caret_column()
	var line_text := get_line(get_caret_line())
	var before := line_text.substr(caret_col - 1, 1) if caret_col > 0 else ""
	if before != "" and not (before in code_completion_prefixes):
		var saved := code_completion_prefixes
		var temp := saved.duplicate()
		temp.append(before)
		code_completion_prefixes = temp
		request_code_completion(true)
		code_completion_prefixes = saved
	else:
		request_code_completion(true)

func _on_text_changed() -> void:
	if _suppress_text_signal or document == null:
		return
	var structural := _apply_typing_fixes()
	document.text = text
	document.is_modified = true
	text_edited.emit(document)
	if not structural:
		_maybe_autocomplete()

## As-you-type fixes. Returns true when a structural edit changed the caret context
## (so completion should not be requested this change). `func name ` -> `name()` with
## the caret between the parens; otherwise collapse a just-typed mid-line double space.
func _apply_typing_fixes() -> bool:
	if _complete_func_parens():
		return true
	_collapse_double_space()
	return false

## Typing a space right after `func name` turns it into `name()` with the caret inside
## (the user is expected to type the first parameter name there).
func _complete_func_parens() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 1 or get_line(line).substr(column - 1, 1) != " ":
		return false
	if _re_func_name_done.search(get_line(line).substr(0, column - 1)) == null:
		return false
	var paren_pos := column - 1
	_suppress_text_signal = true
	remove_text(line, paren_pos, line, column)
	insert_text_at_caret("()")
	set_caret_line(line)
	set_caret_column(paren_pos + 1)
	_suppress_text_signal = false
	return true

func _collapse_double_space() -> void:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 2:
		return
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != " " or line_text.substr(column - 2, 1) != " ":
		return
	if line_text.substr(0, column - 2).strip_edges() == "":
		return  # leading indentation — leave it
	if _in_string_or_comment(line_text, column):
		return
	_suppress_text_signal = true
	remove_text(line, column - 2, line, column - 1)
	set_caret_line(line)
	set_caret_column(column - 1)
	_suppress_text_signal = false

func _in_string_or_comment(line_text: String, column: int) -> bool:
	var in_string := false
	var quote := ""
	for i in mini(column, line_text.length()):
		var ch := line_text.substr(i, 1)
		if in_string:
			if ch == quote:
				in_string = false
		elif ch == "\"" or ch == "'":
			in_string = true
			quote = ch
		elif ch == "#":
			return true
	return in_string

## Rider-style "as you type": request completion whenever the character just typed
## is part of an identifier or a member-access dot. CodeEdit then filters the
## options we provide by the word under the caret.
func _maybe_autocomplete() -> void:
	var line := get_caret_line()
	var column := get_caret_column()
	var line_text := get_line(line)
	if column <= 0 or column > line_text.length():
		return
	# Naming a new function or parameter — the user is inventing a name, not picking
	# an existing symbol, so don't suggest anything.
	var prefix := line_text.substr(0, column)
	if _re_func_name_typing.search(prefix) != null or _re_func_param_name.search(prefix) != null:
		return
	var ch := line_text.substr(column - 1, 1)
	if ch == "." or ch == "=" or _is_word_char(ch):
		request_code_completion(true)

func _is_word_char(ch: String) -> bool:
	return ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")

func _on_caret_changed() -> void:
	if document == null:
		return
	caret_moved.emit(document, get_caret_line(), get_caret_column())

func _on_code_completion_requested() -> void:
	if document == null:
		return
	DebugLog.line("[trigger] %s line=%d col=%d" % [document.file_name(), get_caret_line(), get_caret_column()])
	completion_requested.emit(document, get_caret_line(), get_caret_column())
