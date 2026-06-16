class_name MatchFill
## Pure: generates the missing `match` case branches for a set of enum values and splices them into
## the document after the match block (each new case gets a `pass` body). Skips values whose case is
## already written. Returns {text, caret_line} (caret on the first new `pass`), or {} when there is
## nothing to add.

static func fill(text: String, header_line: int, values: PackedStringArray) -> Dictionary:
	var lines := text.split("\n")
	if header_line < 0 or header_line >= lines.size():
		return {}
	var header_indent := _indent(lines[header_line])
	var case_indent := header_indent + "\t"
	var body_indent := header_indent + "\t\t"
	# Walk the block: record case labels already present and the last body line to append after.
	var present: Dictionary[String, bool] = {}
	var insert_after := header_line
	var i := header_line + 1
	while i < lines.size():
		var line: String = lines[i]
		if line.strip_edges().is_empty():
			i += 1
			continue
		if _indent(line).length() <= header_indent.length():
			break
		insert_after = i
		if _indent(line).length() == case_indent.length() and line.strip_edges().ends_with(":"):
			var label := line.strip_edges()
			present[label.substr(0, label.length() - 1).strip_edges()] = true
		i += 1
	var block: Array[String] = []
	for value in values:
		if not present.has(value):
			block.append(case_indent + value + ":")
			block.append(body_indent + "pass")
	if block.is_empty():
		return {}
	var result := PackedStringArray()
	for j in lines.size():
		result.append(lines[j])
		if j == insert_after:
			result.append_array(block)
	return {text = "\n".join(result), caret_line = insert_after + 2}

static func _indent(line: String) -> String:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return line.substr(0, n)
