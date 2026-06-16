class_name GdCodeMask
## Pure: returns a line with its trailing comment removed and string *interiors* replaced by
## spaces (quote chars kept, length preserved). Regex lints/fixes then match real code only,
## while kept quotes still let a string-literal rule see `[""]`. Shared by GdLinter + QuickFix.

static func code_only(line: String) -> String:
	var out := ""
	var in_string := false
	var quote := ""
	for i in line.length():
		var ch := line[i]
		if in_string:
			out += ch if ch == quote else " "
			if ch == quote:
				in_string = false
		elif ch == "\"" or ch == "'":
			in_string = true
			quote = ch
			out += ch
		elif ch == "#":
			break
		else:
			out += ch
	return out
