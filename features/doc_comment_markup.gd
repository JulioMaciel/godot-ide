class_name DocCommentMarkup
## Parses a `##` documentation line into styled segments, concealing the Godot BBCode tags
## ([code], [b], [i], [u], [color=…]). Pure/static — DocCommentRenderer draws the result over
## unfocused doc lines as a live preview; the focused line keeps the raw markup (CodeEdit draws it).
##
## Returns [] for a non-doc line (no leading `##`) AND for a doc line that carries no recognized
## tag — in both cases there is nothing to conceal, so the renderer leaves the line to CodeEdit.

## Builds the rendered segments for `line` (the full buffer line, indentation included). The first
## segment begins at the line's first non-whitespace char (the `##` marker), so the renderer can
## position it via the editor's column geometry without measuring tabs itself.
static func parse(line: String) -> Array[DocCommentSegment]:
	var out: Array[DocCommentSegment] = []
	var indent_len := _leading_ws_len(line)
	var s := line.substr(indent_len)
	if not s.begins_with("##"):
		return out
	var code := false
	var bold := false
	var italic := false
	var underline := false
	var has_color := false
	var color := Color.WHITE
	var buffer := ""
	var found_tag := false
	var i := 0
	var n := s.length()
	while i < n:
		if s[i] == "[":
			var close := s.find("]", i)
			if close > i:
				var inner := s.substr(i + 1, close - i - 1)
				var handled := true
				match inner:
					"code", "/code":
						_push(out, buffer, code, bold, italic, underline, has_color, color)
						buffer = ""
						code = inner == "code"
					"b", "/b":
						_push(out, buffer, code, bold, italic, underline, has_color, color)
						buffer = ""
						bold = inner == "b"
					"i", "/i":
						_push(out, buffer, code, bold, italic, underline, has_color, color)
						buffer = ""
						italic = inner == "i"
					"u", "/u":
						_push(out, buffer, code, bold, italic, underline, has_color, color)
						buffer = ""
						underline = inner == "u"
					"/color":
						_push(out, buffer, code, bold, italic, underline, has_color, color)
						buffer = ""
						has_color = false
					_:
						if inner.begins_with("color="):
							_push(out, buffer, code, bold, italic, underline, has_color, color)
							buffer = ""
							has_color = true
							color = Color.from_string(inner.substr(6), Color.WHITE)
						else:
							handled = false
				if handled:
					found_tag = true
					i = close + 1
					continue
		buffer += s[i]
		i += 1
	if not found_tag:
		return []
	_push(out, buffer, code, bold, italic, underline, has_color, color)
	return out

static func _push(out: Array[DocCommentSegment], buffer: String, code: bool, bold: bool, italic: bool, underline: bool, has_color: bool, color: Color) -> void:
	if buffer.is_empty():
		return
	var seg := DocCommentSegment.new()
	seg.text = buffer
	seg.code = code
	seg.bold = bold
	seg.italic = italic
	seg.underline = underline
	seg.has_color = has_color
	seg.color = color
	out.append(seg)

static func _leading_ws_len(line: String) -> int:
	var i := 0
	while i < line.length() and (line[i] == " " or line[i] == "\t"):
		i += 1
	return i
