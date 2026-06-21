class_name ReturnInserter
## Pure: seeds a `return <default>` line into a function body that has none, after the body gained a
## non-void return type. Given the full buffer and the header line index, returns {text} (the rewritten
## buffer) or {} when nothing should change — i.e. `default_value` is "" (void), or the body already
## contains a `return`. Conservative: a body holding any `return` (its own or a nested lambda's) is
## left alone so we never plant a duplicate/unreachable return.

static var _re_return := RegEx.create_from_string("^\\s*return\\b")

## Appends/replaces a `return <default_value>` as the body's last statement. The body spans the lines
## after `header_line` that are blank or indented deeper than the header. A sole `pass` body is
## replaced; otherwise the return goes right after the last non-blank body line, preserving any
## trailing blank separator before the next sibling.
static func with_return(text: String, header_line: int, default_value: String) -> Dictionary:
	if default_value == "":
		return {}  # void — no return value to seed
	var lines := text.split("\n")
	if header_line < 0 or header_line >= lines.size():
		return {}
	var header_indent := _indent_of(lines[header_line])
	var nonblank: Array[int] = []       # body line indices that carry code
	for i in range(header_line + 1, lines.size()):
		var line: String = lines[i]
		if line.strip_edges().is_empty():
			continue  # interior/trailing blank — part of the body, but never the insert anchor
		if _indent_of(line).length() <= header_indent.length():
			break  # dedent → sibling line, body ended
		if _re_return.search(GdCodeMask.code_only(line)) != null:
			return {}  # body already returns — leave it
		nonblank.append(i)
	var return_line := _body_indent(lines, nonblank, header_indent) + "return " + default_value
	if nonblank.size() == 1 and lines[nonblank[0]].strip_edges() == "pass":
		lines[nonblank[0]] = return_line  # replace the placeholder body
	else:
		var at := nonblank[nonblank.size() - 1] + 1 if not nonblank.is_empty() else header_line + 1
		lines.insert(at, return_line)
	return {text = "\n".join(lines)}

## The indent for the inserted line: the existing body's indent when it has code, else one tab
## deeper than the header.
static func _body_indent(lines: PackedStringArray, nonblank: Array[int], header_indent: String) -> String:
	if not nonblank.is_empty():
		return _indent_of(lines[nonblank[0]])
	return header_indent + "\t"

## The leading-whitespace prefix of a line (preserves tabs vs spaces).
static func _indent_of(line: String) -> String:
	return line.substr(0, line.length() - line.strip_edges(true, false).length())
