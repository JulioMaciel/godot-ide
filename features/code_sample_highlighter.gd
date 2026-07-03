class_name CodeSampleHighlighter
## Renders a short GDScript-flavored code sample as RichTextLabel BBCode, coloring keywords,
## built-in types, strings/StringNames, numbers, comments, and calls with the live SyntaxColors
## palette (so a sample matches the real editor's colors — including user overrides — instead of
## one flat color). Pure/static. Hand-scanned (not regex) — samples are short UI strings, not
## real parsing, and this keeps every branch easy to read and verify.

static func to_bbcode(text: String) -> String:
	var out := ""
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "#":
			var j := i
			while j < n and text[j] != "\n":
				j += 1
			out += _span(text.substr(i, j - i), SyntaxColors.comment_color())
			i = j
			continue
		if c == "&" and i + 1 < n and (text[i + 1] == "\"" or text[i + 1] == "'"):
			var j := _scan_string(text, i + 1, text[i + 1])
			out += _span(text.substr(i, j - i), SyntaxColors.string_name_color())
			i = j
			continue
		if c == "\"" or c == "'":
			var j := _scan_string(text, i, c)
			out += _span(text.substr(i, j - i), SyntaxColors.string_color())
			i = j
			continue
		if c.is_valid_int():
			var j := i
			while j < n and (text[j].is_valid_int() or text[j] == "."):
				j += 1
			out += _span(text.substr(i, j - i), SyntaxColors.number_color())
			i = j
			continue
		if _is_word_start(c):
			var j := i
			while j < n and _is_word_char(text[j]):
				j += 1
			var word := text.substr(i, j - i)
			out += _span(word, _word_color(word, text, j))
			i = j
			continue
		out += _escape(c)
		i += 1
	return out

## Scans a quoted string starting at its opening `quote` (index `start`); returns the index
## just past the closing quote (or the string end, if unterminated).
static func _scan_string(text: String, start: int, quote: String) -> int:
	var j := start + 1
	var n := text.length()
	while j < n and text[j] != quote:
		j += 1
	return mini(j + 1, n)

static func _is_word_start(c: String) -> bool:
	return c == "_" or c.to_upper() != c.to_lower()

static func _is_word_char(c: String) -> bool:
	return _is_word_start(c) or c.is_valid_int()

static func _word_color(word: String, full: String, end_pos: int) -> Color:
	if word in GdScriptLexicon.KEYWORDS:
		return SyntaxColors.keyword_color()
	if word in GdScriptLexicon.BUILTIN_TYPES:
		return SyntaxColors.type_color(word)
	if word in GdScriptLexicon.GLOBAL_FUNCTIONS:
		return SyntaxColors.function_color()
	if end_pos < full.length() and full[end_pos] == "(":
		return SyntaxColors.function_color()
	if word.length() > 1 and word == word.to_upper():
		return SyntaxColors.constant_color()
	return ThemeProvider.FG

static func _span(raw: String, color: Color) -> String:
	return "[color=#%s]%s[/color]" % [color.to_html(false), _escape(raw)]

static func _escape(raw: String) -> String:
	var out := ""
	for c in raw:
		if c == "[":
			out += "[lb]"
		elif c == "]":
			out += "[rb]"
		else:
			out += c
	return out
