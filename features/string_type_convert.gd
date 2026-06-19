class_name StringTypeConvert
## Pure: converts a single var/const declaration line between StringName and String. The IDE treats
## string literals as StringName by default (see StringNameLiteralContext), so manual String creation
## is impossible while typing — "Convert to String" is the explicit escape hatch. It strips the `&`
## prefix from the literal AND pins an explicit `: String` type, so the literal-widening can't
## re-promote the line. The reverse re-promotes to `&"…"` + an explicit `: StringName` type.

# g1=indent, g2=var/const, g3=name, g4=declared type ("" when untyped/inferred), g5=op, g6=RHS.
static var _re_decl := RegEx.create_from_string("^(\\s*)(var|const)\\s+(\\w+)\\s*(?::\\s*([A-Za-z_][\\w.]*))?\\s*(:?=)?\\s*(.*)$")

## A `: String`-typed rewrite of `line`, or "" when it isn't a var/const declaration that currently
## resolves to a StringName (typed `StringName` or holding an `&"…"` literal).
static func to_string_decl(line: String) -> String:
	var m := _re_decl.search(line)
	if m == null:
		return ""
	var declared := m.get_string(4)
	var rhs := m.get_string(6).strip_edges()
	var is_stringname := declared == "StringName" or rhs.contains("&\"") or rhs.contains("&'")
	if not is_stringname:
		return ""
	return _rebuild(m.get_string(1), m.get_string(2), m.get_string(3), "String", _strip_ampersand(rhs))

## A `: StringName`-typed rewrite of `line` (re-promoting a plain string literal), or "" when it
## isn't a var/const declaration that currently resolves to a plain String.
static func to_stringname_decl(line: String) -> String:
	var m := _re_decl.search(line)
	if m == null:
		return ""
	var declared := m.get_string(4)
	var rhs := m.get_string(6).strip_edges()
	var has_literal := rhs.begins_with("\"") or rhs.begins_with("'")
	var is_string := declared == "String" or (declared.is_empty() and has_literal)
	if not is_string:
		return ""
	return _rebuild(m.get_string(1), m.get_string(2), m.get_string(3), "StringName", _add_ampersand(rhs))

static func _rebuild(indent: String, kind: String, var_name: String, type_name: String, rhs: String) -> String:
	if rhs.is_empty():
		return "%s%s %s: %s" % [indent, kind, var_name, type_name]
	return "%s%s %s: %s = %s" % [indent, kind, var_name, type_name, rhs]

static func _strip_ampersand(rhs: String) -> String:
	return rhs.replace("&\"", "\"").replace("&'", "'")

static func _add_ampersand(rhs: String) -> String:
	if rhs.begins_with("\"") or rhs.begins_with("'"):
		return "&" + rhs
	return rhs
