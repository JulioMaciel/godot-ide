class_name DictKeyFill
## Pure helpers for intelligent Dictionary literal entry. Given a typed Dictionary declaration
## (`var x: Dictionary[KeyType, ValueType] = { … }`), it extracts the key/value types and builds the
## entry scaffolding. Type-aware key completion only makes sense when the KeyType is an enum/strenum,
## so the editor drives the member popup; this class stays pure (no view/engine references).

## The key and value types of a `Dictionary[K, V]` declaration on `line`, or {} when the line is not a
## typed Dictionary declaration. Splitting on the top-level comma tolerates nested generics in V
## (e.g. `Array[int]`), though inner-typed dicts aren't valid GDScript anyway.
static func parse_types(line: String) -> Dictionary:
	var marker := "Dictionary["
	var idx := line.find(marker)
	if idx < 0:
		return {}
	var inner_start := idx + marker.length()
	var depth := 1
	var i := inner_start
	while i < line.length() and depth > 0:
		var ch := line[i]
		if ch == "[":
			depth += 1
		elif ch == "]":
			depth -= 1
		i += 1
	if depth != 0:
		return {}
	var inner := line.substr(inner_start, i - 1 - inner_start)
	var comma := _top_level_comma(inner)
	if comma < 0:
		return {}
	var key_type := inner.substr(0, comma).strip_edges()
	var value_type := inner.substr(comma + 1).strip_edges()
	if key_type.is_empty() or value_type.is_empty():
		return {}
	return {key_type = key_type, value_type = value_type}

## The index of the first comma at bracket-depth 0 in `inner`, or -1.
static func _top_level_comma(inner: String) -> int:
	var depth := 0
	for i in inner.length():
		var ch := inner[i]
		if ch == "[":
			depth += 1
		elif ch == "]":
			depth -= 1
		elif ch == "," and depth == 0:
			return i
	return -1

## True when the caret on `line` at `column` sits right inside the open brace of a freshly-declared,
## empty `Dictionary[…] = { … }` body — i.e. the first-entry Enter-scaffold should fire. Requires the
## `{` to belong to the declaration's assignment (a `=` before it) and the caret to sit immediately
## after the `{` (only whitespace between), so neither a non-dict block nor a caret past the `}` matches.
static func is_inside_literal(line: String, column: int) -> bool:
	var open := line.rfind("{", column - 1)
	if open < 0:
		return false
	var prefix := line.substr(0, open).rstrip(" \t")
	if not prefix.ends_with("="):
		return false
	if not line.substr(open + 1, column - open - 1).strip_edges().is_empty():
		return false  # caret isn't right inside the open brace (content/`}` already between them)
	return not parse_types(line).is_empty()

## The prefix to pre-insert for an enum key on a fresh dictionary line: the qualifier up to and
## including the trailing dot (`GE.DMG` → `GE.DMG.`). A single-token type (a global strenum holder
## like `Direction`) yields `Direction.`. Returns "" when `key_type` has no dotted/identifier form.
static func key_prefix(key_type: String) -> String:
	if key_type.is_empty() or not (key_type[0] == "_" or key_type[0].to_upper() == key_type[0]):
		return ""
	return key_type + "."

## A single dictionary entry line `<indent><key> : <value>,` for `key` (already fully qualified) and
## the zero value of `value_type`.
static func entry_line(indent: String, key: String, value_type: String) -> String:
	return "%s%s : %s," % [indent, key, ReturnDefaults.value_for(value_type)]

## The full block (one entry per key) to fill an empty enum-keyed Dictionary, each value defaulted to
## the zero of `value_type`. `keys` are fully-qualified (`GE.DMG.fire`). Caller supplies the body
## indent. Returns "" when there are no keys.
static func fill_block(indent: String, keys: PackedStringArray, value_type: String) -> String:
	if keys.is_empty():
		return ""
	var out := PackedStringArray()
	for key in keys:
		out.append(entry_line(indent, key, value_type))
	return "\n".join(out)
