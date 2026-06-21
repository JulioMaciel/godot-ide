class_name ReturnTypeSugar
## Pure: text transforms on a `func` header line, supporting the "force a return type" feature.
##   - `needs_void`  — true for a `func ...():` header (optional @annotations / `static`) that ends
##                     in `:` with NO `->`. Drives the Enter-trigger auto-insert of `-> void`.
##   - `with_void`   — rewrites such a header to carry `-> void` before the trailing `:`.
##   - `return_type_span` — the column span + text of the return-type token on a `func ... -> T:`
##                     line (drives the right-click "is the click on the return type?" check).
##   - `replace_return_type` — swaps that token for a new type.
## All conservative: a non-matching line returns {} / the input unchanged.

# func header ending in `:` with no return arrow. g1 = everything up to and including the `)`.
# The greedy `\(.*\)` + trailing `\s*:\s*$` only matches when the `:` directly follows the params,
# so an already-typed `func f() -> void:` (arrow between `)` and `:`) does NOT match.
static var _re_header := RegEx.create_from_string(
	"^(\\s*(?:@\\w+(?:\\s*\\([^)]*\\))?\\s+)*(?:static\\s+)?func\\s+\\w+\\s*\\(.*\\))\\s*:\\s*$")
# func header WITH a return type. g1 = prefix up to `->`, g2 = the type token, g3 = `:` tail.
static var _re_return := RegEx.create_from_string(
	"^(\\s*(?:@\\w+(?:\\s*\\([^)]*\\))?\\s+)*(?:static\\s+)?func\\s+\\w+\\s*\\(.*\\)\\s*->\\s*)([\\w.\\[\\]]+)(\\s*:.*)$")

## True when `line_text` is a complete `func ...():` header that lacks a `-> Type`.
static func needs_void(line_text: String) -> bool:
	return _re_header.search(line_text) != null

## Inserts ` -> void` before the header's terminal `:`. Returns the line unchanged when it isn't a
## bare (return-typeless) header — callers gate on `needs_void` first.
static func with_void(line_text: String) -> String:
	var m := _re_header.search(line_text)
	if m == null:
		return line_text
	return m.get_string(1) + " -> void:"

## {start, end, type} — the column span (start inclusive, end exclusive) and text of the return-type
## token on a `func ... -> Type:` line, or {} when the line carries no explicit return type.
static func return_type_span(line_text: String) -> Dictionary:
	var m := _re_return.search(line_text)
	if m == null:
		return {}
	return {start = m.get_start(2), end = m.get_end(2), type = m.get_string(2)}

## Swaps the return-type token for `new_type` on a `func ... -> Type:` line; line unchanged otherwise.
static func replace_return_type(line_text: String, new_type: String) -> String:
	var m := _re_return.search(line_text)
	if m == null:
		return line_text
	return m.get_string(1) + new_type + m.get_string(3)
