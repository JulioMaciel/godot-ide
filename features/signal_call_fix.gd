class_name SignalCallFix
## Pure: rewrites a by-name signal call to the direct Godot 4 form on one line —
##   `connect("pressed", cb)`      → `pressed.connect(cb)`
##   `obj.emit_signal("done", x)`  → `obj.done.emit(x)`
##   `connect(&"pressed", cb)`     → `pressed.connect(cb)`   (StringName form too)
## Conservative: only fires when the receiver is a simple dotted identifier chain (or absent) and
## the signal name is a plain identifier literal; anything else (complex receiver, dynamic name,
## unbalanced parens) returns "" so the user resolves it by hand (the lint still flags it).

# Receiver chain (g1, may be empty) + signal method (g2) + `(`. Lookbehind rejects a word/`.`
# before the receiver, so a complex receiver like `get_node("x").connect(` won't match.
static var _re_call := RegEx.create_from_string(
	"(?<![\\w.])((?:[A-Za-z_]\\w*\\.)*)(" + GdLinter.SIGNAL_METHODS + ")\\s*\\(")
static var _re_name := RegEx.create_from_string("^&?[\"']([A-Za-z_]\\w*)[\"']$")

static func to_direct(line: String) -> String:
	var call := _re_call.search(GdCodeMask.code_only(line))
	if call == null:
		return ""
	var open_paren := call.get_end() - 1
	var close_paren := _matching_paren(line, open_paren)
	if close_paren == -1:
		return ""
	var parts := _split_first_arg(line.substr(open_paren + 1, close_paren - open_paren - 1))
	var name_match := _re_name.search(parts[0].strip_edges())
	if name_match == null:
		return ""
	var signal_name := name_match.get_string(1)
	var method := "emit" if call.get_string(2) == "emit_signal" else call.get_string(2)
	var direct := call.get_string(1) + signal_name + "." + method + "(" + parts[1].strip_edges() + ")"
	return line.substr(0, call.get_start(1)) + direct + line.substr(close_paren + 1)

## Index of the `)` matching the `(` at `open_pos`, honouring nested parens and strings; -1 if none.
static func _matching_paren(text: String, open_pos: int) -> int:
	var depth := 0
	var in_string := false
	var quote := ""
	for i in range(open_pos, text.length()):
		var ch := text[i]
		if in_string:
			if ch == quote:
				in_string = false
		elif ch == "\"" or ch == "'":
			in_string = true
			quote = ch
		elif ch == "(":
			depth += 1
		elif ch == ")":
			depth -= 1
			if depth == 0:
				return i
	return -1

## Splits an argument list at its first top-level comma → [first_arg, rest] (rest "" if none).
static func _split_first_arg(args: String) -> PackedStringArray:
	var depth := 0
	var in_string := false
	var quote := ""
	for i in args.length():
		var ch := args[i]
		if in_string:
			if ch == quote:
				in_string = false
		elif ch == "\"" or ch == "'":
			in_string = true
			quote = ch
		elif ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
		elif ch == "," and depth == 0:
			return PackedStringArray([args.substr(0, i), args.substr(i + 1)])
	return PackedStringArray([args, ""])
