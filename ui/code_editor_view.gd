class_name CodeEditorView
extends CodeEdit
## A CodeEdit bound to one EditorDocument. Emits high-level intents; LSP-agnostic.
## One instance per open document; the shell shows the active one.

signal text_edited(doc: EditorDocument)
signal completion_requested(doc: EditorDocument, line: int, column: int)
signal caret_moved(doc: EditorDocument, line: int, column: int)
signal line_left(view: CodeEditorView, line_index: int)
signal trait_import_requested(view: CodeEditorView)
signal trait_expand_requested(view: CodeEditorView, trait_name: String)
signal context_menu_requested(line: int, column: int, screen_pos: Vector2)
signal drop_received(global_pos: Vector2, path: String)
# Ctrl-click on a linkable identifier: jump to its definition (the shell resolves the target).
signal go_to_definition_requested(line: int, column: int)
# Enter on a `strenum Name: a, b` line: the shell creates the strenum file (under strenum/) and opens
# it in the strenum panel. The view removes the sugar line; it carries the raw declaration text.
signal strenum_file_requested(decl_line: String)

var document: EditorDocument

var _suppress_text_signal: bool = false
var _last_caret_line: int = 0
# Trait names provider (set by the shell) — used to validate an `#t Name` Enter-expansion.
var _trait_provider := Callable()
# Hover-doc provider (set by the shell): (line, column) -> BBCode card string ("" = nothing).
var _hover_provider := Callable()
# Whether the last `_get_tooltip` result is a rich symbol card (BBCode) vs a plain diagnostic message.
var _tooltip_is_card: bool = false
# Body line ranges [first, last] of read-only trait mirror blocks in the current buffer.
var _mirror_ranges: Array[Vector2i] = []
# Lines currently marked by diagnostics (so they can be cleared before re-applying).
var _diag_lines: Array[int] = []
# Diagnostic message per line, for the hover tooltip.
var _diag_messages: Dictionary[int, String] = {}
# Floating "comment this line/block" affordance pinned to the focused line.
var _comment_gutter: LineCommentGutter
# Live-preview overlay that renders `##` doc lines as rich text when they aren't the caret line.
var _doc_renderer: DocCommentRenderer
# Overlay that paints a faint `: Type` after each visible inferred `var x :=` declaration.
var _inlay_renderer: InlayHintRenderer
# Ctrl-hover navigation: underline overlay, linkability provider, and the last-queried word span
# (line, start, end) so a moving mouse re-queries the engine only when it crosses to a new identifier.
var _link_overlay: CtrlLinkOverlay
var _link_provider := Callable()
# Enum-key provider for intelligent Dictionary entry: (full_text, key_type) -> PackedStringArray.
var _enum_key_provider := Callable()
# Force-completion trigger check (set by the shell): (InputEventKey) -> bool. Lets the rebindable
# TRIGGER_COMPLETION shortcut decide the key, while the popup-prefix trick stays view-local. When
# unset (e.g. a view-only test), falls back to the default Ctrl+Space.
var _completion_trigger_check := Callable()
var _link_query := Vector3i(-1, -1, -1)
var _link_active := false
var _default_cursor := Control.CURSOR_ARROW

const _DIAG_GUTTER := 0

# Quick-symbols: a digit typed as the first non-whitespace char of a line becomes its
# US-keyboard shifted symbol (index-aligned), e.g. `2` -> `@` for annotations.
const _DIGITS := "1234567890"
const _SYMBOLS := "!@#$%^&*()"

# Naming a new variable/const (`var dj`, `const X`) — inventing a name, not picking a
# symbol, so suppress completion (mirrors the func-name suppression below).
static var _re_var_name_typing := RegEx.create_from_string("^\\s*(?:var|const)\\s+\\w*$")
# Caret right after the `:` of a type hint — declaration (`var x:` / `const x:`) or a
# parameter/lambda (`(x:` / `, y:`). Only types are valid here, so (re)trigger completion.
static var _re_type_hint_colon := RegEx.create_from_string("(?:(?:var|const)\\s+\\w+|[(,]\\s*\\w+)\\s*:$")
# Function-declaration contexts: name being typed (suppress completion), a complete
# name (space -> `()`), and a parameter name being typed before any `:`.
static var _re_func_name_typing := RegEx.create_from_string("^\\s*func\\s+\\w*$")
static var _re_func_name_done := RegEx.create_from_string("^\\s*func\\s+\\w+$")
static var _re_func_param_name := RegEx.create_from_string("^\\s*func\\s+\\w+\\s*\\([^):]*$")
# A complete func signature (with optional `-> Type`) ending in `=>`; group 1 = signature.
static var _re_oneline_func := RegEx.create_from_string("^(\\s*func\\s+\\w+\\s*\\([^)]*\\)(?:\\s*->\\s*[\\w.\\[\\]]+)?)\\s*=>$")
# A complete func signature `func name(...)` — prefix before a just-typed `-` → ` -> `.
static var _re_func_sig := RegEx.create_from_string("^\\s*func\\s+\\w+\\s*\\(.*\\)$")
# Prefix ending in a declaration keyword (so the next token is a NAME, not a type) —
# used to suppress the v2/v2i abbreviation in `var v2`, `func v2`, etc.
static var _re_naming_tail := RegEx.create_from_string("(?:var|const|func|class|class_name|enum|signal)\\s+$")
# A Dictionary-typed declaration on the current line (for the `[` -> `{` value fix).
static var _re_dict_decl := RegEx.create_from_string("(?:var|const)\\s+\\w+\\s*:\\s*Dictionary")

func _ready() -> void:
	text_changed.connect(_on_text_changed)
	caret_changed.connect(_on_caret_changed)
	code_completion_requested.connect(_on_code_completion_requested)
	focus_exited.connect(_on_focus_exited)
	focus_entered.connect(_on_focus_entered)
	_comment_gutter = LineCommentGutter.new()
	_comment_gutter.attach(self)
	_comment_gutter.toggle_requested.connect(toggle_comment)
	_doc_renderer = DocCommentRenderer.new()
	_doc_renderer.attach(self)
	_inlay_renderer = InlayHintRenderer.new()
	_inlay_renderer.attach(self)
	_link_overlay = CtrlLinkOverlay.new()
	_link_overlay.attach(self)
	_default_cursor = mouse_default_cursor_shape

## Attaches a document and configures appearance/behaviour. Setting the initial
## text must not be reported as a user edit, so the change signal is suppressed.
func bind_document(p_document: EditorDocument, highlighter: CodeHighlighter, tab_size: int) -> void:
	document = p_document
	_configure(highlighter, tab_size)
	_suppress_text_signal = true
	text = document.text
	_suppress_text_signal = false
	_refresh_mirror_ranges()

func set_trait_provider(provider: Callable) -> void:
	_trait_provider = provider

## Supplies the hover-doc provider: `cb(line, column) -> String` returning a BBCode card for the
## symbol under the mouse (or "" for none). Decoupled like the trait provider — the view holds no
## engine reference.
func set_hover_provider(provider: Callable) -> void:
	_hover_provider = provider

## Supplies the inlay-hint type provider: `cb(full_text, line_text) -> String` (the inferred type of
## an untyped `var x :=` line, "" otherwise). Decoupled like the hover provider — the view holds no
## engine reference; it just forwards to the overlay.
func set_type_hint_provider(provider: Callable) -> void:
	if _inlay_renderer != null:
		_inlay_renderer.set_provider(provider)

## Supplies the Ctrl-hover linkability provider: `cb(line, column) -> bool` (true when the symbol there
## has a definition/doc target). Decoupled like the hover provider — the view holds no engine reference.
func set_link_provider(provider: Callable) -> void:
	_link_provider = provider

## Supplies the enum-key provider for intelligent Dictionary entry: `cb(full_text, key_type) ->
## PackedStringArray` (fully-qualified member names of an enum-like Dictionary key type, [] when it
## isn't one). Decoupled like the other providers — the view holds no engine reference.
func set_enum_key_provider(provider: Callable) -> void:
	_enum_key_provider = provider

## Supplies the force-completion trigger check: `cb(key: InputEventKey) -> bool` (true when the key
## event matches the rebindable TRIGGER_COMPLETION shortcut). Decoupled like the other providers —
## the view holds no ShortcutRegistry reference.
func set_completion_trigger_check(check: Callable) -> void:
	_completion_trigger_check = check

## True when this key event should force a completion popup — the rebindable binding when the shell
## injected one, else the default Ctrl+Space (so a view-only test works without a registry).
func _triggers_completion(key: InputEventKey) -> bool:
	if _completion_trigger_check.is_valid():
		return _completion_trigger_check.call(key)
	return key.ctrl_pressed and key.keycode == KEY_SPACE

func _configure(highlighter: CodeHighlighter, tab_size: int) -> void:
	syntax_highlighter = highlighter
	indent_size = tab_size
	indent_use_spaces = false
	indent_automatic = true
	auto_brace_completion_enabled = true
	code_completion_enabled = true
	context_menu_enabled = false  # replaced by our context-aware menu (RMB → context_menu_requested)
	# Teach CodeEdit that `#` starts a line comment. Without this its built-in string-region
	# tracking (is_in_string) parses quotes/apostrophes INSIDE comments — e.g. "that's" or a
	# `&"..."` in a docstring — as real string delimiters, so every line below is mistaken for
	# being inside a string. CodeEdit then wraps ALL completion options in quotes (types shown
	# as "Attribute"). Registering the comment delimiter makes it skip comment content.
	if not has_comment_delimiter("#"):
		add_comment_delimiter("#", "")
	# Chars that open an empty-word popup (CodeEdit only shows an empty-word popup
	# when the char before the caret is one of these): member `.`, type hint `:`,
	# assignment `=`, call `(`.
	code_completion_prefixes = PackedStringArray([".", ":", "=", "("])
	gutters_draw_line_numbers = true
	# Leftmost gutter (index 0) shows a diagnostic dot per error/warning line.
	add_gutter(0)
	set_gutter_type(_DIAG_GUTTER, TextEdit.GUTTER_TYPE_ICON)
	set_gutter_width(_DIAG_GUTTER, 18)
	# Set anchors AND offsets so the view fills the host immediately, regardless of
	# when it is added (set_anchors_preset alone leaves offsets, yielding 0x0 size
	# when no later layout pass runs — e.g. opening a file while the app is idle).
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background := StyleBoxFlat.new()
	background.bg_color = ThemeProvider.PANEL
	# Subtle always-visible panel border (the persistent indicator delineating each editor panel).
	background.border_color = ThemeProvider.OVERLAY
	background.set_border_width_all(1)
	add_theme_stylebox_override(&"normal", background)
	# Drop the bright white focus outline drawn when this panel is focused — seamless, VSCode-style.
	# The always-visible `normal` border above stays as the panel indicator.
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	add_theme_color_override(&"font_color", ThemeProvider.FG)
	add_theme_color_override(&"caret_color", ThemeProvider.FG)
	add_theme_color_override(&"selection_color", ThemeProvider.SELECTION)
	add_theme_color_override(&"current_line_color", ThemeProvider.CURRENT_LINE)
	add_theme_color_override(&"line_number_color", ThemeProvider.FG_DIM)
	_apply_current_line_highlight()

## Drop target for a tab dragged onto the editing area (CodeEdit otherwise swallows the drop search
## at its own mouse_filter STOP before it ever reaches the owning EditorGroup ancestor — see
## `EditorGroup.accept_drop`, which this forwards to via the shell).
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has(TabStrip.DRAG_TAB_KEY)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	drop_received.emit(get_global_transform() * at_position, data[TabStrip.DRAG_TAB_KEY])

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_update_ctrl_link(mm.position, mm.ctrl_pressed)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			var at := get_line_column_at_pos(mb.position)
			context_menu_requested.emit(at.y, at.x, get_global_transform() * mb.position)
			accept_event()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.ctrl_pressed and _link_active:
			# Ctrl-click on the underlined identifier → jump to its definition (shell resolves it).
			var pos := get_line_column_at_pos(mb.position)
			go_to_definition_requested.emit(pos.y, pos.x)
			_clear_ctrl_link()
			accept_event()
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	# Ctrl released → drop any active Ctrl-hover link affordance.
	if key.keycode == KEY_CTRL and not key.pressed:
		_clear_ctrl_link()
	if not key.pressed:
		return
	# Read-only: swallow edits aimed inside a synced trait mirror (edit the source instead).
	if _traits_enabled() and _is_editing_key(key) and _caret_in_mirror():
		DebugLog.line("[trait] read-only mirror — edit the trait source")
		accept_event()
		return
	if key.unicode == 39 and not (key.ctrl_pressed or key.alt_pressed or key.meta_pressed):
		# Bare apostrophe key always means a double-quote in this project (GDScript strings
		# are written with " throughout) — saves pressing Shift for the common case. Mutating
		# the event and letting it fall through to CodeEdit's native handler means auto-brace
		# pairing still applies, just paired on " instead of '.
		key.unicode = 34
	if key.unicode == 34 and not (key.ctrl_pressed or key.alt_pressed or key.meta_pressed):
		# Closing a string (whether by skip-over of an auto-paired closer, or a genuine
		# insertion) — widen it to a StringName literal first if the slot calls for one, so
		# the native close/skip-over that follows operates on the already-widened line.
		_maybe_widen_stringname_close()
	if _triggers_completion(key):
		DebugLog.line("[trigger] force completion")
		_force_completion()
		accept_event()
	elif key.unicode == 46 and get_code_completion_selected_index() >= 0:
		# Rider behaviour: typing '.' accepts the highlighted option, adds the dot,
		# then re-suggests for the chosen type (driven by as-you-type).
		DebugLog.line("[dot-accept] confirm selected + '.'")
		confirm_code_completion()
		insert_text_at_caret(".")
		accept_event()
	elif (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_TAB) and (_try_commit_postfix() or _try_commit_override()):
		accept_event()
	elif (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_TAB) and get_code_completion_selected_index() < 0 and (_try_dict_key_scaffold() or _try_expand_trait() or _try_expand_strenum() or _try_add_return_type() or _try_expand_var_value()):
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

## Right before a `"` closes the string the caret is currently inside (skip-over of an
## auto-paired closer, or a genuine insertion when there's none), widens it to a StringName
## literal by inserting `&` before the opening quote — when that slot is explicitly
## StringName-typed (see StringNameLiteralContext). Runs pre-emptively from `_gui_input` so
## the native close/skip-over that follows (which doesn't always raise `text_changed` —
## skip-over is a pure caret move) sees an already-widened line either way.
func _maybe_widen_stringname_close() -> void:
	var line := get_caret_line()
	var column := get_caret_column()
	var line_text := get_line(line)
	var start := _open_double_quote_start(line_text, column)
	if start < 0:
		return
	if start > 0 and line_text.substr(start - 1, 1) == "&":
		return  # already a StringName literal
	if not StringNameLiteralContext.is_stringname_position(text, line, start):
		return
	_suppress_text_signal = true
	set_line(line, line_text.substr(0, start) + "&" + line_text.substr(start))
	set_caret_line(line)
	set_caret_column(column + 1)
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

## The column of the opening quote of the double-quoted string currently open at `column`,
## or -1 when `column` isn't inside one (also -1 inside a comment, or inside a single-quoted
## string — StringName widening only targets the project's standard `"` strings).
func _open_double_quote_start(line_text: String, column: int) -> int:
	var quote_start := -1
	var quote := ""
	for i in mini(column, line_text.length()):
		var ch := line_text.substr(i, 1)
		if quote_start >= 0:
			if ch == quote:
				quote_start = -1
		elif ch == "\"" or ch == "'":
			quote_start = i
			quote = ch
		elif ch == "#":
			return -1
	return quote_start if quote == "\"" else -1

## On Enter on a `strenum Name: a, b, c` line, asks the shell to create the strenum file under
## strenum/ (and open it in the strenum panel), then removes the sugar line from this buffer. Returns
## true (consumes the Enter) when the line was a strenum declaration.
func _try_expand_strenum() -> bool:
	var line := get_caret_line()
	var line_text := get_line(line)
	if not StringEnumExpander.is_declaration(line_text):
		return false
	cancel_code_completion()
	var anchor := ScrollAnchor.new(self)  # keep the first visible line fixed across the line removal
	_suppress_text_signal = true
	# Delete the whole sugar line (incl. its trailing newline when not the last line) — the strenum's
	# real source now lives in its own file under strenum/, created by the shell.
	if line + 1 < get_line_count():
		remove_text(line, 0, line + 1, 0)
	else:
		remove_text(line, 0, line, line_text.length())
	set_caret_line(clampi(line, 0, maxi(0, get_line_count() - 1)))
	set_caret_column(0)
	_suppress_text_signal = false
	anchor.restore()
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)
	strenum_file_requested.emit(line_text)
	return true

## On Enter, expands a `#t TraitName` line into the trait's read-only mirror block. Only
## consumes Enter when the name is a known trait (else the line stays a normal comment).
## The controller does the insertion via `insert_trait_block` (it owns the trait bodies).
func _try_expand_trait() -> bool:
	if not _traits_enabled():
		return false
	var line_text := get_line(get_caret_line())
	if not TraitMirror.is_import_line(line_text):
		return false
	var trait_name := TraitMirror.import_partial(line_text)
	if trait_name.is_empty() or not _trait_known(trait_name):
		return false
	cancel_code_completion()
	trait_expand_requested.emit(self, trait_name)
	return true

func _trait_known(trait_name: String) -> bool:
	if not _trait_provider.is_valid():
		return false
	var names: PackedStringArray = _trait_provider.call()
	return trait_name in names

## Replaces the current `#t ...` line with a multi-line trait mirror block. Called by the
## TraitController; reported as an edit so the tab/auto-save react, then mirror ranges refresh.
func insert_trait_block(block_text: String) -> void:
	var line := get_caret_line()
	var line_text := get_line(line)
	var anchor := ScrollAnchor.new(self)  # keep the first visible line fixed across the multi-line insert
	_suppress_text_signal = true
	remove_text(line, 0, line, line_text.length())
	set_caret_line(line)
	set_caret_column(0)
	insert_text_at_caret(block_text)
	_suppress_text_signal = false
	anchor.restore()
	_refresh_mirror_ranges()
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

func _traits_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.TRAITS_ENABLED, true)

## Recomputes the body line ranges of trait mirror blocks (the read-only spans). Body lines
## are between the `#region`/`#endregion` markers; the marker lines stay editable.
func _refresh_mirror_ranges() -> void:
	_mirror_ranges.clear()
	if not _traits_enabled():
		return
	for block in TraitBlockParser.mirrors(text):
		if block.end_line - 1 >= block.start_line + 1:
			_mirror_ranges.append(Vector2i(block.start_line + 1, block.end_line - 1))

func _caret_in_mirror() -> bool:
	var line := get_caret_line()
	for range_lines in _mirror_ranges:
		if line >= range_lines.x and line <= range_lines.y:
			return true
	return false

## Keys that would modify the buffer (so they can be blocked inside a read-only mirror).
func _is_editing_key(key: InputEventKey) -> bool:
	if key.ctrl_pressed and (key.keycode == KEY_V or key.keycode == KEY_X):
		return true  # paste / cut
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return false
	match key.keycode:
		KEY_BACKSPACE, KEY_DELETE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB:
			return true
	return key.unicode >= 32

func _on_text_changed() -> void:
	if _suppress_text_signal or document == null:
		return
	var structural := _apply_typing_fixes()
	document.text = text
	document.is_modified = true
	_refresh_mirror_ranges()
	text_edited.emit(document)
	if not structural:
		_maybe_autocomplete()

## As-you-type fixes. Returns true when a structural edit changed the caret context
## (so completion should not be requested this change). `func name ` -> `name()` with
## the caret between the parens; otherwise collapse a just-typed mid-line double space.
func _apply_typing_fixes() -> bool:
	if _expand_new_line_sugar():
		return true
	if _expand_oneline_func():
		return true
	if _complete_func_parens():
		return true
	if _expand_return_arrow():
		return true
	if _expand_zero_float():
		return true
	if _expand_vector_abbrev():
		return true
	if _expand_var_value():
		return true
	if _dict_bracket_to_brace():
		return true
	if _try_dict_value_separator():
		return true
	if _quick_symbol():
		return true
	if _shift_logical_operator():
		return true
	if _expand_stringname_const():
		return true
	_collapse_double_space()
	return false

## On an otherwise-empty line, expands a typed keyword prefix (v→`var `, f→`func ():`, …) the moment
## it uniquely matches, placing the caret where the user continues typing. Fires only when the line's
## sole content is the prefix and the caret sits at its end. Gated by `editor/newline_sugar`.
func _expand_new_line_sugar() -> bool:
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.NEWLINE_SUGAR, true):
		return false
	var line := get_caret_line()
	var column := get_caret_column()
	var line_text := get_line(line)
	if column != line_text.length():
		return false  # only at the end of the line
	var indent := line_text.substr(0, line_text.length() - line_text.strip_edges(true, false).length())
	var prefix := line_text.substr(indent.length())
	var result := NewLineSugar.expand(prefix)
	if result.is_empty():
		return false
	# `ret` inside a typed function seeds `return <default>` (return 0) instead of a bare `return `.
	if prefix == "ret":
		var above := PackedStringArray()
		for i in range(line):
			above.append(get_line(i))
		var typed := NewLineSugar.ret_with_default("\n".join(above), indent.length())
		if not typed.is_empty():
			result = typed
	var expansion: String = result.text
	var caret_offset: int = result.caret
	_suppress_text_signal = true
	remove_text(line, indent.length(), line, line_text.length())
	set_caret_line(line)
	set_caret_column(indent.length())
	insert_text_at_caret(expansion)
	set_caret_column(indent.length() + caret_offset)
	_suppress_text_signal = false
	return true

## Typing `=>` at the end of a function signature expands it to a one-line body:
## `func square(x) => x * x` -> `func square(x): return x * x` (caret after `return `).
## GDScript natively allows one-line bodies, so the result runs in stock Godot.
func _expand_oneline_func() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 2:
		return false
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != ">" or line_text.substr(column - 2, 1) != "=":
		return false
	if _in_string_or_comment(line_text, column):
		return false
	var m := _re_oneline_func.search(line_text.substr(0, column))
	if m == null:
		return false
	_suppress_text_signal = true
	remove_text(line, 0, line, column)
	set_caret_line(line)
	set_caret_column(0)
	insert_text_at_caret(m.get_string(1) + ": return ")
	_suppress_text_signal = false
	return true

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

## Typing `-` right after a func signature's `)` expands to ` -> ` (the return-type
## arrow), caret left ready to type the type: `func foo()` + `-` -> `func foo() -> `.
func _expand_return_arrow() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 2:
		return false
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != "-" or line_text.substr(column - 2, 1) != ")":
		return false
	if _in_string_or_comment(line_text, column):
		return false
	if _re_func_sig.search(line_text.substr(0, column - 1)) == null:
		return false
	_suppress_text_signal = true
	remove_text(line, column - 1, line, column)
	set_caret_line(line)
	set_caret_column(column - 1)
	insert_text_at_caret(" -> ")
	_suppress_text_signal = false
	return true

## Typing a second `0` directly after `=` (ignoring spaces) means a float: `x = 00`
## becomes `x = 0.` with the caret after the dot, ready for the fractional part.
func _expand_zero_float() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 2:
		return false
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != "0" or line_text.substr(column - 2, 1) != "0":
		return false
	var i := column - 2
	while i > 0 and line_text.substr(i - 1, 1) == " ":
		i -= 1
	if i <= 0 or line_text.substr(i - 1, 1) != "=":
		return false
	if _in_string_or_comment(line_text, column):
		return false
	_suppress_text_signal = true
	remove_text(line, column - 1, line, column)
	set_caret_line(line)
	set_caret_column(column - 1)
	insert_text_at_caret(".")
	_suppress_text_signal = false
	return true

## Vector abbreviations in a type/value position: `v2`+space -> `Vector2 `, and
## `v2i` -> `Vector2i` (no space needed). Scoped to standalone tokens that are NOT a
## declaration name (`var v2`, param names…) so it never clobbers an identifier.
func _expand_vector_abbrev() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 1:
		return false
	var line_text := get_line(line)
	if _in_string_or_comment(line_text, column):
		return false
	var last := line_text.substr(column - 1, 1)
	if last == " ":  # space typed right after `v2`
		return _try_vector_token(line, column - 1, "v2", "Vector2", true)
	if last == "i":  # `i` typed, completing `v2i`
		return _try_vector_token(line, column, "v2i", "Vector2i", false)
	return false

## Replaces the `abbr` token ending at `token_end` (exclusive) with `full` when it is a
## standalone, non-naming token. `keep_trailing` leaves the char after the token (the space).
func _try_vector_token(line: int, token_end: int, abbr: String, full: String, keep_trailing: bool) -> bool:
	var line_text := get_line(line)
	var start := token_end - abbr.length()
	if start < 0 or line_text.substr(start, abbr.length()) != abbr:
		return false
	if start > 0 and _is_word_char(line_text.substr(start - 1, 1)):
		return false  # part of a longer identifier (e.g. `prov2`)
	var before := line_text.substr(0, start)
	if _re_naming_tail.search(before) != null or _re_func_param_name.search(before) != null:
		return false  # naming a new symbol, not referencing a type
	_suppress_text_signal = true
	remove_text(line, start, line, token_end)
	set_caret_line(line)
	set_caret_column(start)
	insert_text_at_caret(full)
	set_caret_column(start + full.length() + (1 if keep_trailing else 0))
	_suppress_text_signal = false
	return true

## Typing a space after a `var/const NAME <value>` shorthand (no `=`/`:`) rewrites it to a fully-typed
## literal: `var n 9 ` → `var n: int = 9`. The value is classified by VarValueSugar (int/float/bool/
## StringName/Vector). Declaration-only; the helper bails on anything it doesn't recognise. Gated by
## `editor/var_value_sugar`. (The Enter trigger is `_try_expand_var_value` in `_gui_input`.)
func _expand_var_value() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	var line_text := get_line(line)
	if column != line_text.length() or column < 1 or line_text.substr(column - 1, 1) != " ":
		return false  # trigger is a trailing space at the end of the line
	var result := _resolve_var_value_rewrite(line_text)
	if result.is_empty():
		return false
	var new_line: String = result.line
	var caret: int = result.caret
	_suppress_text_signal = true
	remove_text(line, 0, line, line_text.length())
	set_caret_line(line)
	set_caret_column(0)
	insert_text_at_caret(new_line)
	set_caret_column(caret)
	_suppress_text_signal = false
	return true

## Enter on a `var/const NAME <value>` shorthand: rewrites the declaration (same as the space trigger)
## and then drops to a fresh indented line — "complete and move on". Returns true (consumes Enter) when
## an expansion happened. Reported as an edit so the tab/auto-save/lint react.
func _try_expand_var_value() -> bool:
	var line := get_caret_line()
	var line_text := get_line(line)
	if get_caret_column() != line_text.length():
		return false  # only when the caret sits at the end of the shorthand
	var result := _resolve_var_value_rewrite(line_text)
	if result.is_empty():
		return false
	var new_line: String = result.line
	var indent := new_line.substr(0, new_line.length() - new_line.strip_edges(true, false).length())
	var anchor := ScrollAnchor.new(self)  # keep the first visible line fixed across the added line
	cancel_code_completion()
	_suppress_text_signal = true
	remove_text(line, 0, line, line_text.length())
	set_caret_line(line)
	set_caret_column(0)
	insert_text_at_caret(new_line + "\n" + indent)
	_suppress_text_signal = false
	anchor.restore()
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)
	return true

func _var_value_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.VAR_VALUE_SUGAR, true)

## Shared VarValueSugar resolution for both entry points — the space-trigger (_expand_var_value,
## in _apply_typing_fixes) and the Enter/Tab-trigger (_try_expand_var_value, in the Enter/Tab sugar
## chain). Centralizes the enabled-toggle check, the in-string/comment guard, and the rewrite call so
## the two triggers can't drift out of sync; each caller keeps its own trigger-shape guard and mutation.
func _resolve_var_value_rewrite(line_text: String) -> Dictionary:
	if not _var_value_enabled():
		return {}
	if _in_string_or_comment(line_text, line_text.length()):
		return {}
	return VarValueSugar.rewrite(line_text)

## Enter on a `func ...():` header that lacks a return type forces `-> void` in, then drops to an
## indented body line ("complete and move on"). Returns true (consumes Enter) when it fired. The `f`
## sugar already emits `-> void`, so this only fires on a hand-typed header. Gated by
## `editor/force_return_type`. Reported as an edit so the tab/auto-save/lint react.
func _try_add_return_type() -> bool:
	if not _force_return_type_enabled():
		return false
	var line := get_caret_line()
	var line_text := get_line(line)
	if get_caret_column() != line_text.length():
		return false  # only when the caret sits at the end of the header
	if _in_string_or_comment(line_text, line_text.length()):
		return false
	if not ReturnTypeSugar.needs_void(line_text):
		return false
	cancel_code_completion()
	var new_line := ReturnTypeSugar.with_void(line_text)
	var indent := new_line.substr(0, new_line.length() - new_line.strip_edges(true, false).length())
	var anchor := ScrollAnchor.new(self)  # keep the first visible line fixed across the added body line
	_suppress_text_signal = true
	remove_text(line, 0, line, line_text.length())
	set_caret_line(line)
	set_caret_column(0)
	insert_text_at_caret(new_line + "\n" + indent + "\t")  # body is one level deeper than the header
	_suppress_text_signal = false
	anchor.restore()
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)
	return true

func _force_return_type_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.FORCE_RETURN_TYPE, true)

## Typing `[` to start a Dictionary literal value swaps it to `{` (Dictionary syntax),
## keeping the auto-closed pair and the caret between the braces. Same-line decl only.
func _dict_bracket_to_brace() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 1:
		return false
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != "[":
		return false
	var prefix := line_text.substr(0, column - 1).rstrip(" \t")
	if not prefix.ends_with("=") or prefix.ends_with("=="):
		return false  # the `[` must start the assigned value
	if _re_dict_decl.search(prefix) == null:
		return false
	if _in_string_or_comment(line_text, column):
		return false
	var has_close := column < line_text.length() and line_text.substr(column, 1) == "]"
	_suppress_text_signal = true
	remove_text(line, column - 1, line, column + (1 if has_close else 0))
	set_caret_line(line)
	set_caret_column(column - 1)
	insert_text_at_caret("{}" if has_close else "{")
	set_caret_column(column)  # between the braces
	_suppress_text_signal = false
	return true

## Enter inside an enum-keyed `Dictionary[Enum, V] = { … }` literal: drop to a fresh body line,
## pre-insert the enum-key prefix (`GE.DMG.`), and pop the member completion. Fires both for the first
## entry (caret in the empty `{}`) and for a continuation (Enter at the end of a completed entry line),
## so each new line auto-scaffolds the next key. Returns true (consumes Enter) when it scaffolded.
func _try_dict_key_scaffold() -> bool:
	if not _enum_key_provider.is_valid():
		return false
	var line := get_caret_line()
	var line_text := get_line(line)
	var column := get_caret_column()
	# First entry: caret sits inside the declaration's own empty `{}`.
	if DictKeyFill.is_inside_literal(line_text, column):
		return _scaffold_first_entry(line, line_text)
	# Continuation: caret at the end of a completed entry line (`<indent>KEY : VALUE`) inside the literal.
	if column == line_text.length() and line_text.strip_edges().contains(":"):
		var decl := _enclosing_dict_decl_line(line)
		if not decl.is_empty():
			return _scaffold_continuation_entry(line, line_text, decl)
	return false

## Scaffolds the first entry of an empty literal: splices `\n<indent>PREFIX\n` before the closing `}`,
## leaving it on its own line. `decl_text` is the declaration line itself.
func _scaffold_first_entry(line: int, decl_text: String) -> bool:
	var key_type: String = DictKeyFill.parse_types(decl_text).get("key_type", "")
	var prefix := DictKeyFill.key_prefix(key_type)
	if prefix.is_empty() or _enum_key_provider.call(text, key_type).is_empty():
		return false
	cancel_code_completion()
	var base_indent := _leading_ws(decl_text)
	var indent := base_indent + "\t"
	_suppress_text_signal = true
	insert_text_at_caret("\n" + indent + prefix + "\n" + base_indent)
	set_caret_line(line + 1)
	set_caret_column(indent.length() + prefix.length())
	_suppress_text_signal = false
	_report_scaffold_edit()
	request_code_completion(true)  # pop the enum members for the just-inserted prefix
	return true

## Scaffolds a follow-on entry below a completed one: ensures the current entry ends with `,`, then
## adds `<indent>PREFIX` on a new line. `decl_text` is the enclosing declaration line.
func _scaffold_continuation_entry(line: int, line_text: String, decl_text: String) -> bool:
	var key_type: String = DictKeyFill.parse_types(decl_text).get("key_type", "")
	var prefix := DictKeyFill.key_prefix(key_type)
	if prefix.is_empty() or _enum_key_provider.call(text, key_type).is_empty():
		return false
	cancel_code_completion()
	var indent := _leading_ws(line_text)
	var comma := "" if line_text.strip_edges().ends_with(",") else ","
	_suppress_text_signal = true
	insert_text_at_caret(comma + "\n" + indent + prefix)
	set_caret_line(line + 1)
	set_caret_column(indent.length() + prefix.length())
	_suppress_text_signal = false
	_report_scaffold_edit()
	request_code_completion(true)
	return true

func _leading_ws(line_text: String) -> String:
	return line_text.substr(0, line_text.length() - line_text.strip_edges(true, false).length())

func _report_scaffold_edit() -> void:
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

## When a postfix-template completion is selected (its `insert_text` carries the PostfixTemplate
## SENTINEL), Enter/Tab rewrites the statement (`velocity.length().if` → `if velocity.length():`)
## instead of inserting the option text. Only fires for a statement-start chain at the end of the
## line; any other case is consumed gracefully (the typed text is left as-is, never the sentinel).
## Returns true when it handled the commit.
func _try_commit_postfix() -> bool:
	var idx := get_code_completion_selected_index()
	if idx < 0:
		return false
	var insert := String(get_code_completion_option(idx).get("insert_text", ""))
	if not insert.begins_with(PostfixTemplate.SENTINEL):
		return false
	var id := insert.substr(PostfixTemplate.SENTINEL.length())
	var line := get_caret_line()
	var line_text := get_line(line)
	var caret := get_caret_column()
	var indent := _leading_ws(line_text)
	if caret == line_text.length():
		var dot := line_text.substr(0, caret).rfind(".")
		if dot > indent.length():
			var receiver := PostfixTemplate.trailing_receiver(line_text.substr(0, dot))
			# Statement-start chain only: the receiver must begin right after the indent.
			if not receiver.is_empty() and dot - receiver.length() == indent.length():
				var result := PostfixTemplate.expand(receiver, id)
				if not result.is_empty():
					_suppress_text_signal = true
					cancel_code_completion()
					remove_text(line, indent.length(), line, caret)
					set_caret_line(line)
					set_caret_column(indent.length())
					insert_text_at_caret(result.text)
					set_caret_column(indent.length() + int(result.caret))
					_suppress_text_signal = false
					_report_scaffold_edit()
					return true
	cancel_code_completion()  # a sentinel option that doesn't fit — consume, never insert the sentinel
	return true

## When a multi-line override-stub completion is selected, Enter/Tab commits it as a re-indented
## insert: the typed partial is replaced by the stub with every continuation line carrying the line's
## base indent (CodeEdit's plain word-replace would leave the body un-indented for nested classes).
## Recognised by the selected option's `insert_text` spanning lines (DETAIL_OVERRIDE). Returns true
## when handled; false lets the normal single-line confirmation proceed.
func _try_commit_override() -> bool:
	var idx := get_code_completion_selected_index()
	if idx < 0:
		return false
	var option := get_code_completion_option(idx)
	var stub := String(option.get("insert_text", ""))
	if not stub.contains("\n"):
		return false  # ordinary single-line completion — let CodeEdit handle it
	var line := get_caret_line()
	var line_text := get_line(line)
	var caret := get_caret_column()
	var word_start := caret
	while word_start > 0 and _is_word_char(line_text.substr(word_start - 1, 1)):
		word_start -= 1
	var base_indent := _leading_ws(line_text)
	var stub_lines := stub.split("\n")
	var rebuilt := stub_lines[0]
	for i in range(1, stub_lines.size()):
		rebuilt += "\n" + base_indent + stub_lines[i]
	_suppress_text_signal = true
	cancel_code_completion()
	remove_text(line, word_start, line, caret)
	set_caret_line(line)
	set_caret_column(word_start)
	insert_text_at_caret(rebuilt)
	_suppress_text_signal = false
	_report_scaffold_edit()
	return true

## After an enum key is completed on a dict-literal body line (`<indent>GE.DMG.fire` with the caret at
## its end and no `:` yet), auto-append ` : ` and wait for the value. Recognises completion by the line
## being a fully-qualified key whose prefix matches the enclosing Dictionary's key type. Returns true
## when it appended (a structural edit, so completion isn't re-requested this change).
func _try_dict_value_separator() -> bool:
	if not _enum_key_provider.is_valid():
		return false
	var line := get_caret_line()
	var line_text := get_line(line)
	var column := get_caret_column()
	if column != line_text.length():
		return false
	var body := line_text.strip_edges()
	if body.is_empty() or body.contains(":") or body.ends_with("."):
		return false
	var decl := _enclosing_dict_decl_line(line)
	if decl.is_empty():
		return false
	var key_type: String = DictKeyFill.parse_types(decl).get("key_type", "")
	var prefix := DictKeyFill.key_prefix(key_type)
	if prefix.is_empty() or not body.begins_with(prefix):
		return false
	var names: PackedStringArray = _enum_key_provider.call(text, key_type)
	if not (body in names):
		return false  # not a complete, valid enum key yet
	_suppress_text_signal = true
	insert_text_at_caret(" : ")
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)
	return true

## The text of the `Dictionary[K, V] = {` declaration line enclosing the body line `line` (scanning up
## past entry lines for the open `{`), or "" when `line` isn't inside such a literal.
func _enclosing_dict_decl_line(line: int) -> String:
	var i := line - 1
	while i >= 0:
		var t := get_line(i)
		if t.contains("{") and not DictKeyFill.parse_types(t).is_empty():
			return t
		if t.contains("}"):
			return ""
		i -= 1
	return ""

## A digit typed as the first non-whitespace char of a line → its shifted symbol
## (`2`→`@`, etc.), for typing annotations/comments without Shift. Off by default
## (`editor/quick_symbols`) since it overrides plain digit-at-line-start input.
func _quick_symbol() -> bool:
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.QUICK_SYMBOLS, false):
		return false
	var column := get_caret_column()
	if column < 1:
		return false
	var line := get_caret_line()
	var line_text := get_line(line)
	var idx := _DIGITS.find(line_text.substr(column - 1, 1))
	if idx == -1 or line_text.substr(0, column - 1).strip_edges() != "":
		return false  # not a digit, or not the first non-whitespace char
	_suppress_text_signal = true
	remove_text(line, column - 1, line, column)
	set_caret_line(line)
	set_caret_column(column - 1)
	insert_text_at_caret(_SYMBOLS.substr(idx, 1))
	_suppress_text_signal = false
	return true

## Input-shifting (safe subset): in an `<operand> ` slot, typing `7` -> `&& ` and `\`
## -> `|| ` (the keys whose Shift form is `&`/`|`), avoiding Shift for logical operators.
## Only fires where the bare `7`/`\` would be invalid GDScript, so it can't eat a number.
## `1`->`!` is intentionally NOT done — a bare `1` is a valid number everywhere `!` fits.
## Off by default (`editor/input_shifting`).
func _shift_logical_operator() -> bool:
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.INPUT_SHIFTING, false):
		return false
	var column := get_caret_column()
	if column < 3:
		return false
	var line := get_caret_line()
	var line_text := get_line(line)
	var op := ""
	match line_text.substr(column - 1, 1):
		"7": op = "&&"
		"\\": op = "||"
		_: return false
	# Require `<operand><space>` immediately before the typed key (so a number/`\` there
	# would be a syntax error — meaning the user means the operator).
	if line_text.substr(column - 2, 1) != " " or not _is_operand_char(line_text.substr(column - 3, 1)):
		return false
	if _in_string_or_comment(line_text, column):
		return false
	_suppress_text_signal = true
	remove_text(line, column - 1, line, column)
	set_caret_line(line)
	set_caret_column(column - 1)
	insert_text_at_caret(op + " ")
	_suppress_text_signal = false
	return true

func _is_operand_char(ch: String) -> bool:
	return _is_word_char(ch) or ch == ")" or ch == "]" or ch == "\"" or ch == "'"

## Typing a second space right after a value-less `const NAME : StringName` declaration
## auto-fills the project-convention literal: `&"<class>_<name>"` (matches the BodyPart/
## strenum convention). Requires the file to declare a `class_name` (the literal's prefix);
## without one there is nothing to qualify the value with, so the keys fall through to the
## normal double-space collapse.
func _expand_stringname_const() -> bool:
	var line := get_caret_line()
	var column := get_caret_column()
	if column < 2:
		return false
	var line_text := get_line(line)
	if line_text.substr(column - 1, 1) != " " or line_text.substr(column - 2, 1) != " ":
		return false
	if _in_string_or_comment(line_text, column):
		return false
	var const_name := StringNameConstExpander.match_declaration(line_text.substr(0, column - 2))
	if const_name.is_empty():
		return false
	var class_name_str := DocumentScanner.declared_class_name(text)
	if class_name_str.is_empty():
		return false
	var value := StringNameConstExpander.value_literal(class_name_str, const_name)
	_suppress_text_signal = true
	remove_text(line, column - 2, line, column)
	set_caret_line(line)
	set_caret_column(column - 2)
	insert_text_at_caret(" = &\"%s\"" % value)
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
	# Trait import line (`#t`, `#t Dam`): offer the trait menu instead of code completion.
	if _traits_enabled() and TraitMirror.is_import_line(line_text):
		trait_import_requested.emit(self)
		return
	# Naming a new variable, function, or parameter — the user is inventing a name, not
	# picking an existing symbol, so don't suggest anything.
	var prefix := line_text.substr(0, column)
	if _re_var_name_typing.search(prefix) != null \
			or _re_func_name_typing.search(prefix) != null \
			or _re_func_param_name.search(prefix) != null:
		return
	var ch := line_text.substr(column - 1, 1)
	if ch == "." or ch == "=" or _is_word_char(ch):
		request_code_completion(true)
	elif ch == ":" and _re_type_hint_colon.search(prefix) != null:
		# Just typed the `:` of a type hint — re-query so only types are offered (and any
		# stale name-completion popup is replaced).
		request_code_completion(true)

func _is_word_char(ch: String) -> bool:
	return _is_ident(ch)

static func _is_ident(ch: String) -> bool:
	return ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")

## The [start, end) column span of the identifier covering `column` in `line_text`, or Vector2i(-1, -1)
## when the column isn't on (or just past) a word. Static so it's unit-testable without a live view.
static func word_span(line_text: String, column: int) -> Vector2i:
	if column < 0 or column > line_text.length():
		return Vector2i(-1, -1)
	# The char under the caret, or the one just before it (so the right edge of a word still counts).
	var at := column
	if at >= line_text.length() or not _is_ident(line_text[at]):
		at = column - 1
	if at < 0 or at >= line_text.length() or not _is_ident(line_text[at]):
		return Vector2i(-1, -1)
	var start := at
	while start > 0 and _is_ident(line_text[start - 1]):
		start -= 1
	var end := at + 1
	while end < line_text.length() and _is_ident(line_text[end]):
		end += 1
	return Vector2i(start, end)

## Updates the Ctrl-hover affordance for the mouse at `pos`: underlines the identifier there + shows a
## pointing-hand cursor when it resolves to a definition target, else clears. Re-queries the engine only
## when the mouse crosses to a different identifier (the span cache), so a held Ctrl-drag stays cheap.
func _update_ctrl_link(pos: Vector2, ctrl_held: bool) -> void:
	if not ctrl_held or not _link_provider.is_valid():
		_clear_ctrl_link()
		return
	var at := get_line_column_at_pos(pos)
	var line_text := get_line(at.y) if at.y >= 0 and at.y < get_line_count() else ""
	var span := word_span(line_text, at.x)
	if span.x < 0:
		_clear_ctrl_link()
		return
	if at.y == _link_query.x and span.x == _link_query.y and span.y == _link_query.z:
		return  # same identifier already evaluated this gesture
	_link_query = Vector3i(at.y, span.x, span.y)
	if bool(_link_provider.call(at.y, at.x)):
		_link_active = true
		_link_overlay.set_link(at.y, span.x, span.y)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		_link_active = false
		_link_overlay.clear()
		mouse_default_cursor_shape = _default_cursor

func _clear_ctrl_link() -> void:
	_link_query = Vector3i(-1, -1, -1)
	if _link_active:
		_link_active = false
		_link_overlay.clear()
		mouse_default_cursor_shape = _default_cursor

func _on_caret_changed() -> void:
	if document == null:
		return
	var current_line := get_caret_line()
	if current_line != _last_caret_line:
		line_left.emit(self, _last_caret_line)
		_last_caret_line = current_line
	caret_moved.emit(document, current_line, get_caret_column())

func _on_focus_exited() -> void:
	if document != null:
		line_left.emit(self, get_caret_line())
	# The current-line highlight is drawn from caret position alone, regardless of focus —
	# without this it stays visible on a CodeEdit that is no longer the focused panel.
	highlight_current_line = false
	_clear_ctrl_link()  # don't leave a dangling underline/hand cursor when focus moves away

func _on_focus_entered() -> void:
	_apply_current_line_highlight()

## Shows the current-line highlight only when both the setting is on AND this view has focus.
func _apply_current_line_highlight() -> void:
	highlight_current_line = has_focus() and Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.HIGHLIGHT_CURRENT_LINE, true)

## Comments/uncomments the focused line, or the whole selected block (commenting if any line
## isn't yet commented, else uncommenting — see CommentToggle). Driven by the gutter affordance
## and the toggle-comment shortcut / double-Ctrl gesture. Reported as an edit so the tab/auto-save/
## lint react; a fully read-only trait-mirror range is left untouched (edit the trait source).
func toggle_comment() -> void:
	if document == null:
		return
	var target := CommentToggle.selection_range(has_selection(), get_caret_line(),
		get_selection_from_line(), get_selection_to_line(), get_selection_to_column())
	if _traits_enabled() and _range_in_mirror(target.x, target.y):
		DebugLog.line("[comment] read-only mirror — edit the trait source")
		return
	var lines := PackedStringArray()
	for i in range(target.x, target.y + 1):
		lines.append(get_line(i))
	var toggled := CommentToggle.toggle(lines)
	var had_selection := has_selection()
	_suppress_text_signal = true
	for offset in toggled.size():
		set_line(target.x + offset, toggled[offset])
	if had_selection:
		select(target.x, 0, target.y, get_line(target.y).length())
	else:
		set_caret_line(target.x)
		set_caret_column(clampi(get_caret_column(), 0, get_line(target.x).length()))
	_suppress_text_signal = false
	_refresh_mirror_ranges()
	if _comment_gutter != null:
		_comment_gutter.refresh()
	document.text = text
	document.is_modified = true
	text_edited.emit(document)

## Moves the focused line — or the whole selected block — one row up (direction = LineMover.UP) or
## down (LineMover.DOWN), swapping it with the adjacent line; the caret/selection follow the block.
## Driven by the rebindable Alt+Up / Alt+Down shortcuts. Reported as an edit so the tab/auto-save/lint
## react; a move that would touch a read-only trait-mirror line (block or its swap partner) is refused.
func move_lines(direction: int) -> void:
	if document == null:
		return
	var target := CommentToggle.selection_range(has_selection(), get_caret_line(),
		get_selection_from_line(), get_selection_to_line(), get_selection_to_column())
	# The block plus the single adjacent line it swaps with must all be outside any read-only mirror.
	var span_lo := target.x if direction == LineMover.DOWN else target.x - 1
	var span_hi := target.y + 1 if direction == LineMover.DOWN else target.y
	if _traits_enabled() and _range_in_mirror(span_lo, span_hi):
		DebugLog.line("[move-line] read-only mirror — edit the trait source")
		return
	var lines := PackedStringArray()
	for i in get_line_count():
		lines.append(get_line(i))
	var result := LineMover.move(lines, target.x, target.y, direction)
	if result.is_empty():
		return  # already at the buffer boundary
	var new_lines: PackedStringArray = result.lines
	# Capture caret/selection columns to re-apply after the line indices shift by `direction`.
	var had_selection := has_selection()
	var sel_from_line := get_selection_from_line()
	var sel_from_col := get_selection_from_column()
	var sel_to_line := get_selection_to_line()
	var sel_to_col := get_selection_to_column()
	var caret_col := get_caret_column()
	_suppress_text_signal = true
	for i in range(span_lo, span_hi + 1):
		set_line(i, new_lines[i])  # only the swap window changed; everything else stays put
	if had_selection:
		select(sel_from_line + direction, sel_from_col, sel_to_line + direction, sel_to_col)
	else:
		var new_line := get_caret_line() + direction
		set_caret_line(new_line)
		set_caret_column(clampi(caret_col, 0, get_line(new_line).length()))
	_suppress_text_signal = false
	_refresh_mirror_ranges()
	document.text = text
	document.is_modified = true
	text_edited.emit(document)

func _range_in_mirror(from_line: int, to_line: int) -> bool:
	for i in range(from_line, to_line + 1):
		for range_lines in _mirror_ranges:
			if i >= range_lines.x and i <= range_lines.y:
				return true
	return false

## Re-applies the line-decoration settings live (current-line highlight + the comment gutter),
## called by the shell when their toggles change.
func refresh_line_decorations() -> void:
	_apply_current_line_highlight()
	if _comment_gutter != null:
		_comment_gutter.refresh()
	if _doc_renderer != null:
		_doc_renderer.queue_redraw()
	if _inlay_renderer != null:
		_inlay_renderer.queue_redraw()

## Replaces one line's text in place (used by auto type-by-value). Does not disturb
## the caret on other lines; reported as an edit so the document stays in sync.
func apply_explicit_type(line_index: int, new_text: String) -> void:
	if line_index < 0 or line_index >= get_line_count():
		return
	_suppress_text_signal = true
	set_line(line_index, new_text)
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true

## Replaces one line's text and places the caret at `caret_col` (used by auto-spacing).
## Not reported as a user edit, so it won't re-arm the debounce/auto-save loop.
func apply_formatted_line(line_index: int, new_text: String, caret_col: int) -> void:
	if line_index < 0 or line_index >= get_line_count():
		return
	_suppress_text_signal = true
	set_line(line_index, new_text)
	set_caret_line(line_index)
	set_caret_column(clampi(caret_col, 0, new_text.length()))
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true

## Replaces one line (used by a quick-fix), keeping the caret on it and reporting an edit so
## the tab/auto-save/lint react. The caret column is clamped to the new line length.
func apply_quick_fix(line_index: int, new_text: String) -> void:
	if line_index < 0 or line_index >= get_line_count():
		return
	_suppress_text_signal = true
	set_line(line_index, new_text)
	set_caret_line(line_index)
	set_caret_column(clampi(get_caret_column(), 0, new_text.length()))
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

## Replaces the line span [from_line, to_line] with `new_text` (a Dictionary-literal fill). Reported
## as an edit so the tab/auto-save/lint react; the caret lands on the first filled entry line.
func replace_dict_literal(from_line: int, to_line: int, new_text: String) -> void:
	if from_line < 0 or to_line >= get_line_count() or from_line > to_line:
		return
	var anchor := ScrollAnchor.new(self)  # keep the first visible line fixed across the multi-line replace
	_suppress_text_signal = true
	remove_text(from_line, 0, to_line, get_line(to_line).length())
	set_caret_line(from_line)
	set_caret_column(0)
	insert_text_at_caret(new_text)
	set_caret_line(mini(from_line + 1, get_line_count() - 1))
	set_caret_column(get_line(get_caret_line()).length())
	_suppress_text_signal = false
	anchor.restore()
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

## Replaces the whole buffer (used by find/replace), placing the caret and keeping the
## document in sync. Reported as an edit so tab-dirty/auto-save react.
func set_document_text(new_text: String, caret_line: int, caret_col: int) -> void:
	_suppress_text_signal = true
	text = new_text
	set_caret_line(clampi(caret_line, 0, maxi(0, get_line_count() - 1)))
	set_caret_column(clampi(caret_col, 0, get_line(get_caret_line()).length()))
	_suppress_text_signal = false
	if document != null:
		document.text = text
		document.is_modified = true
		text_edited.emit(document)

## Marks lines flagged by diagnostics: a faint line tint (red errors / yellow warnings) plus
## a gutter dot, and stores the message for the hover tooltip. Previous marks are cleared
## first; out-of-range lines (stale after edits) are skipped.
func apply_diagnostics(diagnostics: Array[Diagnostic]) -> void:
	for marked in _diag_lines:
		if marked < get_line_count():
			set_line_background_color(marked, Color(0, 0, 0, 0))
			set_line_gutter_icon(marked, _DIAG_GUTTER, null)
	_diag_lines.clear()
	_diag_messages.clear()
	# Apply warnings first so an error on the same line wins the tint/gutter/message.
	var ordered := diagnostics.duplicate()
	ordered.sort_custom(func(a: Diagnostic, b: Diagnostic) -> bool: return not a.is_error() and b.is_error())
	for diag in ordered:
		if diag.line < 0 or diag.line >= get_line_count():
			continue
		var tint := ThemeProvider.ERROR if diag.is_error() else ThemeProvider.WARNING
		tint.a = 0.16
		set_line_background_color(diag.line, tint)
		set_line_gutter_icon(diag.line, _DIAG_GUTTER, DiagnosticIcons.error_icon() if diag.is_error() else DiagnosticIcons.warning_icon())
		_diag_lines.append(diag.line)
		_diag_messages[diag.line] = diag.message

## The diagnostic message on a line, or "" — used by the hover tooltip + tests.
func diagnostic_at_line(line: int) -> String:
	return _diag_messages.get(line, "")

## Hover text: a flagged line shows its diagnostic message (plain); otherwise the symbol under the
## mouse shows a rich signature card from the hover provider. The chosen kind is recorded so
## `_make_custom_tooltip` knows whether to parse BBCode.
func _get_tooltip(at_position: Vector2) -> String:
	var pos := get_line_column_at_pos(Vector2i(at_position))
	var diag: String = _diag_messages.get(pos.y, "")
	if not diag.is_empty():
		_tooltip_is_card = false
		return diag
	if document != null and _hover_provider.is_valid():
		var card: String = _hover_provider.call(pos.y, pos.x)
		_tooltip_is_card = not card.is_empty()
		return card
	_tooltip_is_card = false
	return ""

## Renders the hover text in a styled panel: a symbol card parses BBCode (rich); a diagnostic
## message stays plain. Returning a Control overrides the default plain tooltip; this is called
## even when `for_text` is empty (e.g. hovering a symbol with no doc), so return null then —
## otherwise an empty panel still pops up (see Control._make_custom_tooltip docs).
func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.is_empty():
		return null
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	style.set_content_margin_all(8)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override(&"panel", style)
	var label := RichTextLabel.new()
	label.bbcode_enabled = _tooltip_is_card
	label.fit_content = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_color_override(&"default_color", ThemeProvider.FG)
	label.text = for_text
	panel.add_child(label)
	return panel

func _on_code_completion_requested() -> void:
	if document == null:
		return
	DebugLog.line("[trigger] %s line=%d col=%d" % [document.file_name(), get_caret_line(), get_caret_column()])
	completion_requested.emit(document, get_caret_line(), get_caret_column())
