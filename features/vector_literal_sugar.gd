class_name VectorLiteralSugar
## Pure: classifies a `v<a>,<b>[,<c>[,<d>]]` value token into a typed Vector construction. The comma
## count picks the dimension (2→Vector2, 3→Vector3, 4→Vector4) and a `.` in any value picks the float
## variant (else the `i` variant). Used by VarValueSugar as the vector branch of the typed var-value
## shorthand. Conservative: a non-`v` token, a bad value, or a wrong component count returns {}.

static var _re_number := RegEx.create_from_string("^-?(\\d+\\.?\\d*|\\.\\d+)$")

## Returns {type, value} for a vector token (e.g. "v2,4" → {"Vector2i", "Vector2i(2,4)"}), or {}.
static func classify(token: String) -> Dictionary:
	if not token.begins_with("v"):
		return {}
	var values := _parse_values(token.substr(1))
	if values.is_empty():
		return {}  # not 2-4 valid numbers
	var type_name := _type_name(values.size(), _is_float(values))
	if type_name.is_empty():
		return {}
	return {type = type_name, value = "%s(%s)" % [type_name, ",".join(values)]}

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
