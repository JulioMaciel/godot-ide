class_name VarValueSugar
## Pure: the typed var-value shorthand. On a `var`/`const NAME <value>` line — no `=`, no `:` (the
## absence of `=` is the opt-in signal, distinguishing it from a reference like `var x = foo`) —
## rewrites the declaration to a fully-typed literal: `var n 9` → `var n: int = 9`. The single value
## token is classified:
##   9        → int        9
##   9.9      → float      9.9
##   t|true   → bool       true        (f|false → false)
##   v2,4     → Vector2i   Vector2i(2,4)   (via VectorLiteralSugar; 2/3/4 comps, `.`→float variant)
##   <word>   → StringName &"word"     (project convention: never plain String)
## Declaration-only and conservative: a bare decl (no value), an `=`/`:` form, or an unclassifiable
## token returns {} so the user's text is left untouched. The view triggers it on a trailing space or
## on Enter (the optional trailing whitespace below covers both).

# var/const NAME <token> — token is a single non-space run; trailing whitespace (the trigger) optional.
static var _re_decl := RegEx.create_from_string(
	"^(\\s*)(var|const)\\s+([A-Za-z_]\\w*)\\s+(\\S+?)\\s*$")
static var _re_int := RegEx.create_from_string("^-?\\d+$")
static var _re_float := RegEx.create_from_string("^-?(\\d+\\.\\d*|\\.\\d+)$")
static var _re_ident := RegEx.create_from_string("^[A-Za-z_]\\w*$")

## Returns {line, caret} for the rewritten declaration, or {} when `line_text` isn't a recognised
## `var/const NAME <value>` shorthand.
static func rewrite(line_text: String) -> Dictionary:
	var m := _re_decl.search(line_text)
	if m == null:
		return {}
	var classified := _classify(m.get_string(4))
	if classified.is_empty():
		return {}
	var new_line := "%s%s %s: %s = %s" % [
		m.get_string(1), m.get_string(2), m.get_string(3), classified.type, classified.value]
	return {line = new_line, caret = new_line.length()}

## Maps a value token to {type, value} (the literal as it should appear in source), or {} when the
## token isn't a recognised value. Order matters: the bool keywords are also valid identifiers, so
## they must be matched before the StringName fallback.
static func _classify(token: String) -> Dictionary:
	if token == "t" or token == "true":
		return {type = "bool", value = "true"}
	if token == "f" or token == "false":
		return {type = "bool", value = "false"}
	var vector := VectorLiteralSugar.classify(token)
	if not vector.is_empty():
		return vector
	if _re_int.search(token) != null:
		return {type = "int", value = token}
	if _re_float.search(token) != null:
		return {type = "float", value = token}
	if _re_ident.search(token) != null:
		return {type = "StringName", value = "&\"%s\"" % token}
	return {}
