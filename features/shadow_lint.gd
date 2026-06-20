class_name ShadowLint
## Pure in-process lint that flags identifier *declarations* whose name shadows a built-in Godot
## name reachable from the script: a member (property / method / signal / constant) of the `extends`
## base class and its ancestors (via ClassDB), or a global identifier (built-in function / constant /
## Variant type / engine class name). The GDScript compiler reports these only as **warnings**
## (SHADOWED_VARIABLE_BASE_CLASS / SHADOWED_GLOBAL_IDENTIFIER) — and those aren't even reachable
## headless — so per project policy we surface them as ERRORS. Covers `var`/`const` declarations,
## function parameters and `for` loop variables. Lines are masked via GdCodeMask so a name inside a
## comment/string never trips a rule. The only state is a per-base ClassDB name cache.

# `var`/`const NAME` — leading annotations (`@onready`) and `static` are skipped; group 1 is the name.
static var _re_decl := RegEx.create_from_string("^\\s*(?:@\\w+\\s+)*(?:static\\s+)?(?:var|const)\\s+([A-Za-z_]\\w*)")
# A single-line `func name(<params>)` header — group 1 is the raw parameter list (may be empty).
static var _re_func := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+[A-Za-z_]\\w*\\s*\\((.*)\\)")
# `for NAME in …` — group 1 is the loop variable.
static var _re_for := RegEx.create_from_string("^\\s*for\\s+([A-Za-z_]\\w*)\\s+in\\b")
# The leading identifier of a parameter segment (its name, before any `: Type` / `:= default`).
static var _re_lead_ident := RegEx.create_from_string("^\\s*([A-Za-z_]\\w*)")

# Global identifiers (always shadowable, independent of the base class).
static var _globals: Dictionary[StringName, bool] = {}
# Per-base member-name set (base class members incl. inherited), cached by base class name.
static var _base_cache: Dictionary[String, Dictionary] = {}

static func check(text: String) -> Array[Diagnostic]:
	var out: Array[Diagnostic] = []
	var base := DocumentScanner.extends_base(text)
	if base.is_empty():
		base = "RefCounted"  # a script with no `extends` derives from RefCounted
	var members := _base_members(base)
	var lines := text.split("\n")
	for i in lines.size():
		var code := GdCodeMask.code_only(lines[i])
		if code.strip_edges().is_empty():
			continue
		var decl := _re_decl.search(code)
		if decl != null:
			_flag(out, i, decl.get_string(1), base, members)
			continue
		var fn := _re_func.search(code)
		if fn != null:
			for param_name in _param_names(fn.get_string(1)):
				_flag(out, i, param_name, base, members)
			continue
		var loop := _re_for.search(code)
		if loop != null:
			_flag(out, i, loop.get_string(1), base, members)
	return out

## Emits a shadow ERROR for `name` if it collides with a base-class member or a global identifier.
## A base-class hit is reported first (it's the more specific, actionable case).
static func _flag(out: Array[Diagnostic], line: int, name: String, base: String, members: Dictionary) -> void:
	if members.has(name):
		out.append(_error(line, "'%s' shadows a '%s' member — rename to avoid shadowing (project rule)." % [name, base]))
	elif _global_names().has(name):
		out.append(_error(line, "'%s' shadows a built-in Godot name — rename to avoid shadowing (project rule)." % name))

## Public member names of `base` (incl. inherited), or an empty set when `base` is not an engine
## class (e.g. a user `class_name` or a path) — globals still apply in that case. Cached per base.
static func _base_members(base: String) -> Dictionary:
	if _base_cache.has(base):
		return _base_cache[base]
	var names: Dictionary = {}
	if ClassDB.class_exists(base):
		for item in ClassDbIndex.members_of(base):
			names[item.text] = true
	_base_cache[base] = names
	return names

## Built-in functions/constants, Variant type names and engine class names — built once.
static func _global_names() -> Dictionary[StringName, bool]:
	if _globals.is_empty():
		for n in GdScriptLexicon.GLOBAL_FUNCTIONS:
			_globals[n] = true
		for n in GdScriptLexicon.GLOBAL_CONSTANTS:
			_globals[n] = true
		for n in GdScriptLexicon.BUILTIN_TYPES:
			_globals[n] = true
		for n in ClassDB.get_class_list():
			_globals[n] = true
	return _globals

## Parameter names from a raw `func` parameter list, splitting on top-level commas only (commas
## inside a default expression's `()`/`[]`/`{}` don't separate params). Each name is the leading
## identifier of its segment.
static func _param_names(param_list: String) -> PackedStringArray:
	var names := PackedStringArray()
	for segment in _split_top_level(param_list):
		var m := _re_lead_ident.search(segment)
		if m != null:
			names.append(m.get_string(1))
	return names

static func _split_top_level(s: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var start := 0
	for i in s.length():
		var ch := s[i]
		if ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
		elif ch == "," and depth == 0:
			parts.append(s.substr(start, i - start))
			start = i + 1
	var tail := s.substr(start)
	if not tail.strip_edges().is_empty():
		parts.append(tail)
	return parts

static func _error(line: int, message: String) -> Diagnostic:
	return Diagnostic.new(Diagnostic.Severity.ERROR, line, message)
