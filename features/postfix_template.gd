class_name PostfixTemplate
## Pure: Rider/IntelliJ-style postfix completion. Typing `<receiver>.<id>` (e.g. `velocity.length().if`)
## and picking the postfix option rewrites the line to the expanded statement (`if velocity.length():`).
## `expand(receiver, id)` returns `{text, caret}` — the new line content (no indent; the editor prepends
## the line's own indent) and the caret column within that content. `trailing_receiver` recovers the
## receiver expression from the text before the postfix dot. The editor recognises a postfix option by
## the SENTINEL prefix on its `insert_text` and commits it via this rewrite (not a plain word-replace).

const SENTINEL := "pf:"  # marks a completion option's insert_text as a postfix template (id follows)

# id -> [format with one "%s" for the receiver, caret rule]. Caret rule "end" = after the whole line;
# an int = a fixed column (used to land on an editable placeholder like the loop var / new var name).
# Appended to the popup DISPLAY (e.g. "if →") so it's never exactly the typed id — CodeEdit hides an
# option whose display equals the fully-typed word, which would make a finished `expr.if` vanish. The
# marker carries no letters, so it can't broaden the subsequence filter. Display-only; commit uses the
# SENTINEL insert_text.
const DISPLAY_SUFFIX := " →"

const _TEMPLATES := {
	"if": ["if %s:", "end"],
	"for": ["for item in %s:", 4],       # caret at the "item" placeholder
	"while": ["while %s:", "end"],
	"var": ["var name = %s", 4],          # caret at the "name" placeholder
	"not": ["not %s", "end"],
	"return": ["return %s", "end"],
	"match": ["match %s:", "end"],
	"print": ["print(%s)", "end"],
	"notnull": ["if %s != null:", "end"],
}

# The trailing identifier/member/call chain of a string (the receiver, recovered at commit time).
static var _re_trailing_chain := RegEx.create_from_string(
	"[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?(?:\\s*\\.\\s*[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?)*$")

## The postfix template ids, in display order (used to build the completion options).
static func ids() -> PackedStringArray:
	return PackedStringArray(_TEMPLATES.keys())

## The rewritten line content + caret for postfix `id` applied to `receiver`, or {} for an unknown id.
static func expand(receiver: String, id: String) -> Dictionary:
	if not _TEMPLATES.has(id):
		return {}
	var entry: Array = _TEMPLATES[id]
	var text: String = entry[0] % receiver
	var caret_rule: Variant = entry[1]
	var caret := text.length() if caret_rule is String else int(caret_rule)
	return {text = text, caret = caret}

## The receiver expression at the end of `before_dot` (the line text up to, but excluding, the postfix
## dot) — the maximal trailing identifier/member/call chain. "" when the tail isn't a clean expression.
static func trailing_receiver(before_dot: String) -> String:
	var m := _re_trailing_chain.search(before_dot)
	return m.get_string(0) if m != null else ""
