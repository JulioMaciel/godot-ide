class_name StringEnumExpander
## Expands the `strenum Name: a, b, c` sugar into a standalone `class_name` holder of prefixed
## StringName constants — the body written to a new file under the project's `strenum/` folder.
## One-way (the on-disk result is plain GDScript that runs in stock Godot). Value =
## `to_snake_case(EnumName)_to_snake_case(member)` to stay collision-safe as Dictionary keys.

static var _re_decl := RegEx.create_from_string("^\\s*strenum\\s+([A-Za-z_]\\w*)\\s*:\\s*(.+?)\\s*$")

static func is_declaration(line: String) -> bool:
	return _re_decl.search(line) != null

## The enum name on a `strenum Name: …` line, or "" when the line isn't a strenum declaration.
static func enum_name_of(line: String) -> String:
	var m := _re_decl.search(line)
	return m.get_string(1) if m != null else ""

## The strenum file name for `enum_name` (snake-cased + `.gd`), e.g. "Quality" → "quality.gd".
static func file_name_for(enum_name: String) -> String:
	return enum_name.to_snake_case() + ".gd"

## The standalone holder file body for a `strenum Name: a, b` line, or "" when the line is not a
## valid strenum declaration. The result is a `class_name` script meant to live at `strenum/<name>.gd`.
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
