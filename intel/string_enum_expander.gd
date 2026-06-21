class_name StringEnumExpander
## Expands the `strenum Name: a, b, c` sugar into a global `class_name` holder of
## prefixed StringName constants. One-way (the on-disk result is plain GDScript that
## runs in stock Godot). Value = `to_snake_case(EnumName)_to_snake_case(member)` to
## stay collision-safe as Dictionary keys (matches the BodyPart convention).

static var _re_decl := RegEx.create_from_string("^\\s*strenum\\s+([A-Za-z_]\\w*)\\s*:\\s*(.+?)\\s*$")

static func is_declaration(line: String) -> bool:
	return _re_decl.search(line) != null

## Returns the multi-line class block, or "" if the line is not a valid strenum decl. A top-level
## `strenum` becomes a global `class_name` holder; an *indented* one (inside a container class)
## becomes an inner `class Name:` block at the same indent — the Enums.Quality.Rare form.
static func expand(line: String) -> String:
	var m := _re_decl.search(line)
	if m == null:
		return ""
	var enum_name := m.get_string(1)
	var members := _parse_members(m.get_string(2))
	if members.is_empty():
		return ""
	var indent := _leading_whitespace(line)
	return _expand_inner(enum_name, members, indent) if not indent.is_empty() else _expand_global(enum_name, members)

static func _expand_global(enum_name: String, members: PackedStringArray) -> String:
	var prefix := enum_name.to_snake_case()
	var out := PackedStringArray()
	out.append("class_name " + enum_name)
	out.append("")
	for member in members:
		out.append("const %s: StringName = &\"%s_%s\"" % [member, prefix, member.to_snake_case()])
	out.append("")
	out.append("const all: Array[StringName] = [%s]" % ", ".join(members))
	return "\n".join(out)

static func _expand_inner(enum_name: String, members: PackedStringArray, indent: String) -> String:
	var prefix := enum_name.to_snake_case()
	var body := indent + "\t"
	var out := PackedStringArray()
	out.append(indent + "class " + enum_name + ":")
	for member in members:
		out.append("%sconst %s: StringName = &\"%s_%s\"" % [body, member, prefix, member.to_snake_case()])
	out.append("%sconst all: Array[StringName] = [%s]" % [body, ", ".join(members)])
	return "\n".join(out)

static func _leading_whitespace(line: String) -> String:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return line.substr(0, n)

static func _parse_members(raw: String) -> PackedStringArray:
	var result := PackedStringArray()
	for token in raw.split(","):
		var member := token.strip_edges()
		if not member.is_empty() and member.is_valid_identifier():
			result.append(member)
	return result
