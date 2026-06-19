class_name StringNameLiteralContext
## Pure: detects whether a string literal being closed should be widened to a real StringName
## (`&"…"`). The IDE treats string literals as StringName *by default* — so ANY var/const
## declaration whose type is untyped/inferred or explicitly `StringName` widens; the only escape
## is an explicit `: String` (produced by "Convert to String", see StringTypeConvert), which is
## left as a plain String. Also widens explicitly-StringName parameter defaults, `return` inside a
## function declared `-> StringName`, and reassignment to an already-StringName-typed variable.
## Lets the user create StringNames without ever typing `&` themselves.

# A var/const declaration value position. Group 1 = the declared type ("" when untyped/inferred).
static var _re_decl_assign := RegEx.create_from_string("(?:var|const)\\s+\\w+\\s*(?::\\s*([A-Za-z_][\\w.]*))?\\s*:?=\\s*$")
static var _re_param_assign := RegEx.create_from_string("[(,]\\s*\\w+\\s*:\\s*StringName\\s*=\\s*$")
static var _re_return := RegEx.create_from_string("^\\s*return\\s*$")
static var _re_reassign := RegEx.create_from_string("^\\s*(?:self\\.)?([A-Za-z_]\\w*)\\s*=\\s*$")
static var _re_func_header := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+\\w+\\s*\\(.*\\)\\s*(?:->\\s*([\\w.]+))?\\s*:\\s*$")

## `text` is the full document; `line`/`start` is the position of the opening quote of the
## string literal currently being closed.
static func is_stringname_position(text: String, line: int, start: int) -> bool:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return false
	var prefix: String = lines[line].substr(0, start)
	var decl := _re_decl_assign.search(prefix)
	if decl != null:
		# Untyped/inferred → StringName by default; explicit `StringName` → keep; `String` → leave plain.
		var declared := decl.get_string(1)
		return declared.is_empty() or declared == "StringName"
	if _re_param_assign.search(prefix) != null:
		return true
	if _re_return.search(prefix) != null:
		return _enclosing_func_return_type(lines, line) == "StringName"
	var m := _re_reassign.search(prefix)
	if m != null:
		return DocumentScanner.var_type(text, m.get_string(1)) == "StringName"
	return false

## Walks up from `line` (skipping blank lines, descending through nested indents) to the
## enclosing `func …:` header and returns its declared return type ("" if none/not found).
static func _enclosing_func_return_type(lines: PackedStringArray, line: int) -> String:
	var bar := _indent_of(lines[line])
	for i in range(line - 1, -1, -1):
		if lines[i].strip_edges().is_empty():
			continue
		var ind := _indent_of(lines[i])
		if ind < bar:
			var m := _re_func_header.search(lines[i])
			if m != null:
				return m.get_string(1)
			bar = ind
	return ""

static func _indent_of(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return n
