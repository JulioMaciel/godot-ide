class_name EnumStrenumConvert
## Pure: converts between a default `enum Name { A, B }` and the IDE's `strenum Name: a, b` sugar.
## enum→strenum lowercases the members; strenum→enum uppercases them. Member values/comments
## (`A = 1  # x`) are dropped. Returns "" when the text isn't the expected declaration.
##
## Note: a `strenum` ultimately expands to a standalone `class_name` holder, so converting an enum
## that is *nested in a class* yields sugar that only fully makes sense at file scope — a known limit.

static var _re_enum := RegEx.create_from_string("(?s)enum\\s+([A-Za-z_]\\w*)\\s*\\{([^}]*)\\}")
static var _re_strenum := RegEx.create_from_string("strenum\\s+([A-Za-z_]\\w*)\\s*:\\s*(.*)")

static func to_strenum(block: String) -> String:
	var m := _re_enum.search(block)
	if m == null:
		return ""
	var lowered := PackedStringArray()
	for member in _members(m.get_string(2)):
		lowered.append(member.to_lower())
	return "strenum %s: %s" % [m.get_string(1), ", ".join(lowered)]

static func to_enum(line: String) -> String:
	var m := _re_strenum.search(line)
	if m == null:
		return ""
	var upper := PackedStringArray()
	for member in _members(m.get_string(2)):
		upper.append(member.to_upper())
	return "enum %s { %s }" % [m.get_string(1), ", ".join(upper)]

static func _members(body: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in body.split(","):
		var name := raw.strip_edges()
		var eq := name.find("=")
		if eq != -1:
			name = name.substr(0, eq).strip_edges()
		var comment := name.find("#")
		if comment != -1:
			name = name.substr(0, comment).strip_edges()
		if not name.is_empty():
			out.append(name)
	return out
