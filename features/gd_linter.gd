class_name GdLinter
## Pure in-process style linter: produces WARNING diagnostics for this project's own documented
## conventions, which the GDScript compiler does NOT flag (they are valid GDScript, just against
## the rules). Each line is masked via GdCodeMask (comments removed, string interiors spaced) so a
## rule can't fire inside a comment/string, while kept quotes let the string-key rule still see a
## literal subscript. No state.

# `: Variant` / `-> Variant` — the project bans Variant-typed declarations.
static var _re_variant := RegEx.create_from_string("(?:->|:)\\s*Variant\\b")
# `var|const NAME := … .get(` — `.get()` returns Variant, so `:=` infers Variant (the CLAUDE.md
# example). The explicit-typed form `var x: T = d.get(...)` is fine and not matched (`:=` only).
static var _re_get_infer := RegEx.create_from_string("\\b(?:var|const)\\s+\\w+\\s*:=\\s*.*\\.get\\s*\\(")
# `ident["literal"]` — a string-literal dictionary key (use a StringName const). `ident[&"x"]`
# (StringName) and `ident[var]` are not matched; a bare array literal `["a"]` has no leading ident.
static var _re_string_key := RegEx.create_from_string("[A-Za-z_]\\w*\\s*\\[\\s*[\"'][^\"']*[\"']\\s*\\]")
# Signal methods called by NAME — banned outright: signals must be referenced directly
# (`pressed.connect(cb)` / `pressed.emit()`), never `connect("pressed", …)` NOR `connect(&"pressed", …)`.
# So both the string and the StringName (`&"…"`) first-arg forms are flagged (note `&?`).
const SIGNAL_METHODS := "connect|disconnect|is_connected|emit_signal"
static var _re_signal_call := RegEx.create_from_string("\\b(?:" + SIGNAL_METHODS + ")\\s*\\(\\s*&?[\"'][^\"']*[\"']")
# Engine methods whose first argument is genuinely a StringName name (groups, input actions, theme
# overrides, meta) — here `&"…"` IS the fix, so only the plain string form is flagged. Shared with
# QuickFix so lint+fix can't drift. `\b` avoids matching inside a longer identifier (`reconnect`).
const NAME_METHODS := "add_to_group|remove_from_group|is_in_group|set_meta|get_meta|has_meta|remove_meta|is_action_\\w+|get_action_\\w+|action_press|action_release|add_theme_\\w+_override|get_theme_\\w+|has_theme_\\w+"
static var _re_name_arg := RegEx.create_from_string("\\b(?:" + NAME_METHODS + ")\\s*\\(\\s*[\"'][^\"']*[\"']")
# `var|const NAME = expr` with neither an explicit `: Type` nor `:=` inference — an untyped decl.
# A `:` (typed or `:=`) breaks `\w+\s*=`; `(?!=)` excludes the `==` comparison.
static var _re_untyped_decl := RegEx.create_from_string("\\b(?:var|const)\\s+\\w+\\s*=(?!=)")
# A `func name(...):` header with NO `-> Type` (the `:` sits right after `)` — a return type would
# put ` -> T` between `)` and `:`, so `\)\s*:` only matches when the return type is absent).
static var _re_func_no_return := RegEx.create_from_string("^(\\s*)(?:static\\s+)?func\\s+\\w+\\s*\\(.*\\)\\s*:")
# A `return <expr>` line (returns a VALUE). Bare `return` / `return` + nothing does not match.
static var _re_return_value := RegEx.create_from_string("^\\s*return\\b\\s*\\S")
# A lambda declaration (`func(`) opening a nested scope whose `return`s belong to it, not the host.
static var _re_lambda := RegEx.create_from_string("\\bfunc\\s*\\(")

static func lint(text: String) -> Array[Diagnostic]:
	var out: Array[Diagnostic] = []
	var lines := text.split("\n")
	for i in lines.size():
		var code := GdCodeMask.code_only(lines[i])
		if code.strip_edges().is_empty():
			continue
		if _re_variant.search(code) != null:
			out.append(_warn(i, "Avoid 'Variant' — declare a concrete type (project rule)."))
		if _re_get_infer.search(code) != null:
			out.append(_warn(i, "':=' on .get() infers Variant — declare a concrete type."))
		if _re_string_key.search(code) != null:
			out.append(_warn(i, "Use a StringName key (&\"…\") instead of a string literal (project rule)."))
		if _re_signal_call.search(code) != null:
			out.append(_warn(i, "Reference the signal directly (e.g. 'pressed.connect(on_pressed)' / 'pressed.emit()'), not by name."))
		if _re_name_arg.search(code) != null:
			out.append(_warn(i, "Use a StringName (&\"…\") for this group/action/theme name (project rule)."))
		if _re_untyped_decl.search(code) != null:
			out.append(_warn(i, "Untyped declaration — use ':=' or an explicit ': Type' (project rule)."))
	_lint_return_types(lines, out)
	return out

## Flags every `func` header that has no declared `-> Type` yet returns a value somewhere in its
## body. Lambdas (`func(`) open their own scope, so their `return`s are skipped (they belong to the
## lambda, not the enclosing function). A function with only bare `return`/no return is not flagged.
static func _lint_return_types(lines: PackedStringArray, out: Array[Diagnostic]) -> void:
	for i in lines.size():
		var header := _re_func_no_return.search(GdCodeMask.code_only(lines[i]))
		if header == null:
			continue
		var header_indent := header.get_string(1).length()
		if _body_returns_value(lines, i + 1, header_indent):
			out.append(_warn(i, "Function returns a value but has no declared return type (project rule)."))

## True if the function body starting at `from` (indented deeper than `header_indent`) returns a
## value. Skips nested lambda bodies so their returns don't count against the host function.
static func _body_returns_value(lines: PackedStringArray, from: int, header_indent: int) -> bool:
	var j := from
	while j < lines.size():
		var code := GdCodeMask.code_only(lines[j])
		if code.strip_edges().is_empty():
			j += 1
			continue
		var indent := _indent_len(code)
		if indent <= header_indent:
			return false
		if _re_lambda.search(code) != null:
			j = _skip_block(lines, j + 1, indent)  # skip the lambda's own deeper-indented body
			continue
		if _re_return_value.search(code) != null:
			return true
		j += 1
	return false

## Index of the first line at or below `indent` (i.e. the end of a block opened at `indent`).
static func _skip_block(lines: PackedStringArray, from: int, indent: int) -> int:
	var j := from
	while j < lines.size():
		var code := GdCodeMask.code_only(lines[j])
		if not code.strip_edges().is_empty() and _indent_len(code) <= indent:
			return j
		j += 1
	return j

static func _indent_len(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return n

static func _warn(line: int, message: String) -> Diagnostic:
	return Diagnostic.new(Diagnostic.Severity.WARNING, line, message)
