class_name SymbolCard
## Formats a resolved engine symbol into the BBCode shown in the hover panel (rich text). Pure/static.
## Mirrors the editor palette (ThemeProvider). The member body reuses ClassMemberDoc.declaration_line
## so the hover card and the doc tab never drift; prose runs through DocMarkup.

const _PROSE_LIMIT := 600  # keep the hover card compact; the full text lives in the doc tab

static func member(doc: ClassMemberDoc) -> String:
	var head := "[b][color=#%s]%s[/color].[color=#%s]%s[/color][/b]" % [
		_hex(ThemeProvider.TYPE), doc.declared_in,
		_hex(_member_color(doc)), doc.member_name]
	var kind := "[color=#%s]%s[/color]" % [_hex(ThemeProvider.FG_DIM), doc.kind_label()]
	var card := "%s\n%s  [code]%s[/code]" % [head, kind, doc.declaration_line()]
	var prose := DocMarkup.to_rtl(_trim(doc.description))
	if not prose.is_empty():
		card += "\n[color=#%s]%s[/color]" % [_hex(ThemeProvider.FG), prose]
	return card

static func cls(class_str: String, chain: PackedStringArray, brief: String = "") -> String:
	var head := "[b][color=#%s]%s[/color][/b]" % [_hex(ThemeProvider.TYPE), class_str]
	var kind := "[color=#%s]class[/color]" % _hex(ThemeProvider.FG_DIM)
	var card := head + "\n" + kind
	if not chain.is_empty():
		card += "  [code]%s[/code]" % " < ".join(chain)
	var prose := DocMarkup.to_rtl(_trim(brief))
	if not prose.is_empty():
		card += "\n[color=#%s]%s[/color]" % [_hex(ThemeProvider.FG), prose]
	return card

## First paragraph only, capped — the hover card is a teaser, not the full reference.
static func _trim(text: String) -> String:
	var first := text
	var para := text.find("\n")
	if para != -1:
		first = text.substr(0, para)
	if first.length() > _PROSE_LIMIT:
		first = first.substr(0, _PROSE_LIMIT).rstrip(" ") + "…"
	return first

static func _member_color(doc: ClassMemberDoc) -> Color:
	match doc.kind:
		ClassMemberDoc.Kind.METHOD: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.SIGNAL: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.CONSTANT: return ThemeProvider.CONSTANT
		ClassMemberDoc.Kind.ENUM: return ThemeProvider.MEMBER
		_: return ThemeProvider.MEMBER

static func _hex(c: Color) -> String:
	return c.to_html(false)
