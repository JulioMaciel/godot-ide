class_name DocMarkup
## Converts Godot's documentation markup (the dialect used inside `<description>` blocks) into
## RichTextLabel BBCode for the hover card + doc page. Pure/static. Handles: code blocks
## ([codeblocks]/[codeblock] + [gdscript]/[csharp] — only the GDScript variant is shown), inline
## [code], cross-references ([Class], [method x], [member x], [param x], [constant x], [enum x],
## [signal x], …) rendered as coloured names, passthrough [b]/[i]/[u]/[url], and [br]/[lb]/[rb].

# Reference tags whose referent is rendered in the "function" colour vs the "member" colour.
const _FUNC_REFS := ["method", "constructor", "operator", "annotation"]
const _MEMBER_REFS := ["member", "param", "constant", "enum", "signal", "theme_item"]
# Inline formatting tags passed straight through to RichTextLabel.
const _PASSTHROUGH := ["b", "/b", "i", "/i", "u", "/u", "s", "/s"]

static func to_rtl(src: String) -> String:
	if src.is_empty():
		return ""
	var out := ""
	var i := 0
	var n := src.length()
	while i < n:
		if src[i] != "[":
			out += src[i]
			i += 1
			continue
		var close := src.find("]", i)
		if close == -1:
			out += src.substr(i)
			break
		var inner := src.substr(i + 1, close - i - 1)
		var after := close + 1
		var head := inner.split(" ", false)[0] if not inner.is_empty() else ""
		# --- Code regions: consume the whole block literally (code may contain '[' ) -----------
		if inner == "gdscript" or inner == "codeblock":
			var region := _take_until(src, after, "[/%s]" % inner)
			out += _code_block(region.text)
			i = region.next
			continue
		if inner == "csharp":
			i = _take_until(src, after, "[/csharp]").next  # show GDScript only
			continue
		if inner == "codeblocks" or inner == "/codeblocks" or inner == "/gdscript" or inner == "/csharp" or inner == "/codeblock":
			i = after
			continue
		# --- Inline + references --------------------------------------------------------------
		i = after
		if inner == "code":
			var c := _take_until(src, after, "[/code]")
			out += "[code][color=#%s]%s[/color][/code]" % [_hex(ThemeProvider.STRING_NAME), c.text]
			i = c.next
		elif inner == "kbd":
			var k := _take_until(src, after, "[/kbd]")
			out += "[code]%s[/code]" % k.text
			i = k.next
		elif inner == "br":
			out += "\n"
		elif inner == "lb":
			out += "["
		elif inner == "rb":
			out += "]"
		elif inner in _PASSTHROUGH or head == "url" or inner == "/url":
			out += "[%s]" % inner  # [b]/[i]/[u]/[s]/[url=…]/[/url]
		elif head in _FUNC_REFS:
			out += _ref(inner, head, ThemeProvider.FUNCTION)
		elif head in _MEMBER_REFS:
			out += _ref(inner, head, ThemeProvider.MEMBER)
		elif " " not in inner and not inner.begins_with("/"):
			# A bare [ClassName] cross-reference.
			out += "[color=#%s]%s[/color]" % [_hex(ThemeProvider.TYPE), inner]
		# else: an unknown tag — drop its markers, keep surrounding text.
	return out

## Renders a `[kind referent]` reference as the referent name (short form) in `color`.
static func _ref(inner: String, head: String, color: Color) -> String:
	var referent := inner.substr(head.length()).strip_edges()
	return "[color=#%s]%s[/color]" % [_hex(color), referent]

static func _code_block(code: String) -> String:
	var trimmed := code.strip_edges(true, true)
	return "\n[code][color=#%s]%s[/color][/code]\n" % [_hex(ThemeProvider.STRING_NAME), trimmed]

## Returns {text, next}: the literal text from `start` up to `marker`, and the index past `marker`
## (or end-of-string if the marker is absent).
static func _take_until(src: String, start: int, marker: String) -> Dictionary:
	var end := src.find(marker, start)
	if end == -1:
		return {text = src.substr(start), next = src.length()}
	return {text = src.substr(start, end - start), next = end + marker.length()}

static func _hex(c: Color) -> String:
	return c.to_html(false)
