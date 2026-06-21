class_name VectorLiteralSugar
## Pure: the `v<a>,<b>[,<c>[,<d>]] ` declaration sugar. On a `var`/`const NAME = v2,4 ` line
## (the trailing space is the trigger, already typed), rewrites it to a fully-typed Vector
## construction: `var NAME: Vector2i = Vector2i(2,4)`. The comma count picks the dimension
## (2→Vector2, 3→Vector3, 4→Vector4) and a `.` in any value picks the float variant (else the
## `i` variant). Declaration-only and conservative: any non-declaration, bad value, or wrong
## component count returns {} so the user's text is left untouched.

static var _re_decl := RegEx.create_from_string(
	"^(\\s*)(var|const)\\s+([A-Za-z_]\\w*)\\s*(:\\s*[\\w.\\[\\]]+)?\\s*=\\s*v(.+)\\s$")
static var _re_number := RegEx.create_from_string("^-?(\\d+\\.?\\d*|\\.\\d+)$")

## Returns {line, caret} for the rewritten declaration, or {} when `line_text` (caret at end,
## trailing trigger space included) isn't a vector-literal declaration we recognise.
static func rewrite(line_text: String) -> Dictionary:
	var m := _re_decl.search(line_text)
	if m == null:
		return {}
	var values := _parse_values(m.get_string(5))
	if values.is_empty():
		return {}  # not 2-4 valid numbers
	var type_name := _type_name(values.size(), _is_float(values))
	if type_name.is_empty():
		return {}
	var indent := m.get_string(1)
	var keyword := m.get_string(2)
	var name := m.get_string(3)
	var existing_hint := m.get_string(4)  # "" when none
	# An already-typed hint wins: the user declared the target type, so build the constructor
	# from it (honouring e.g. `: Vector2` over the value-inferred `Vector2i`). Otherwise insert
	# the inferred hint.
	var hint := existing_hint if not existing_hint.is_empty() else ": " + type_name
	var ctor_type := existing_hint.substr(1).strip_edges() if not existing_hint.is_empty() else type_name
	var ctor := "%s(%s)" % [ctor_type, ",".join(values)]
	var new_line := "%s%s %s%s = %s" % [indent, keyword, name, hint, ctor]
	return {line = new_line, caret = new_line.length()}

## Splits the raw value list on commas, strips each, and validates every component is a number.
## Returns the cleaned components (2-4 of them) or [] on any failure / wrong count.
static func _parse_values(raw: String) -> PackedStringArray:
	var out := PackedStringArray()
	for piece in raw.split(","):
		var value := piece.strip_edges()
		if _re_number.search(value) == null:
			return PackedStringArray()
		out.append(value)
	if out.size() < 2 or out.size() > 4:
		return PackedStringArray()
	return out

static func _is_float(values: PackedStringArray) -> bool:
	for value in values:
		if value.contains("."):
			return true
	return false

static func _type_name(count: int, is_float: bool) -> String:
	match count:
		2: return "Vector2" if is_float else "Vector2i"
		3: return "Vector3" if is_float else "Vector3i"
		4: return "Vector4" if is_float else "Vector4i"
	return ""
