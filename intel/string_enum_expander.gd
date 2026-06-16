class_name StringEnumExpander
## Expands the `strenum Name: a, b, c` sugar into a global `class_name` holder of
## prefixed StringName constants. One-way (the on-disk result is plain GDScript that
## runs in stock Godot). Value = `to_snake_case(EnumName)_to_snake_case(member)` to
## stay collision-safe as Dictionary keys (matches the BodyPart convention).

static var _re_decl := RegEx.create_from_string("^\\s*strenum\\s+([A-Za-z_]\\w*)\\s*:\\s*(.+?)\\s*$")

static func is_declaration(line: String) -> bool:
	return _re_decl.search(line) != null

## Returns the multi-line class block, or "" if the line is not a valid strenum decl.
static func expand(line: String) -> String:
	var m := _re_decl.search(line)
	if m == null:
		return ""
	var enum_name := m.get_string(1)
	var members := _parse_members(m.get_string(2))
	if members.is_empty():
		return ""
	var prefix := enum_name.to_snake_case()
	var out := PackedStringArray()
	out.append("class_name " + enum_name)
	out.append("")
	for member in members:
		out.append("const %s: StringName = &\"%s_%s\"" % [member, prefix, member.to_snake_case()])
	out.append("")
	out.append("const all: Array[StringName] = [%s]" % ", ".join(members))
	return "\n".join(out)

static func _parse_members(raw: String) -> PackedStringArray:
	var result := PackedStringArray()
	for token in raw.split(","):
		var member := token.strip_edges()
		if not member.is_empty() and member.is_valid_identifier():
			result.append(member)
	return result
