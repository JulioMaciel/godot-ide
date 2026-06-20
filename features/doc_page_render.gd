class_name DocPageRender
## Renders a ClassDocPage into the RichTextLabel BBCode shown in a documentation tab: a title +
## inheritance line, the class description, then a section per member kind (each member as a coloured
## declaration followed by its prose). Pure/static. Prose runs through DocMarkup; palette = ThemeProvider.

const _SECTIONS: Array = [
	[ClassMemberDoc.Kind.PROPERTY, "Properties"],
	[ClassMemberDoc.Kind.METHOD, "Methods"],
	[ClassMemberDoc.Kind.SIGNAL, "Signals"],
	[ClassMemberDoc.Kind.CONSTANT, "Constants"],
	[ClassMemberDoc.Kind.ENUM, "Enums"],
]

static func render(page: ClassDocPage) -> String:
	var out := "[font_size=22][b][color=#%s]%s[/color][/b][/font_size]\n" % [_hex(ThemeProvider.TYPE), page.cls]
	if not page.chain.is_empty():
		var hops := PackedStringArray()
		for c in page.chain:
			hops.append("[color=#%s]%s[/color]" % [_hex(ThemeProvider.TYPE), c])
		out += "[color=#%s]Inherits:[/color] %s\n" % [_hex(ThemeProvider.FG_DIM), " < ".join(hops)]
	out += "\n"
	var brief := DocMarkup.to_rtl(page.brief)
	var desc := DocMarkup.to_rtl(page.description)
	if not brief.is_empty():
		out += "[color=#%s]%s[/color]\n\n" % [_hex(ThemeProvider.FG), brief]
	if not desc.is_empty() and desc != brief:
		out += "[color=#%s]%s[/color]\n\n" % [_hex(ThemeProvider.FG), desc]
	for section in _SECTIONS:
		out += _section(page, section[0], section[1])
	return out

static func _section(page: ClassDocPage, kind: ClassMemberDoc.Kind, title: String) -> String:
	var members := page.members_of_kind(kind)
	if members.is_empty():
		return ""
	var out := "\n[font_size=17][color=#%s]%s[/color][/font_size]\n" % [_hex(ThemeProvider.ACCENT), title]
	for m in members:
		out += member_block(m)
	return out

## One member: a coloured `name + signature` declaration and (if any) its prose below.
static func member_block(m: ClassMemberDoc) -> String:
	var out := "\n[b][color=#%s]%s[/color][/b][color=#%s]%s[/color]\n" % [
		_hex(_member_color(m)), m.member_name, _hex(ThemeProvider.FG_DIM), m.signature]
	var prose := DocMarkup.to_rtl(m.description)
	if not prose.is_empty():
		out += "[color=#%s]%s[/color]\n" % [_hex(ThemeProvider.FG), prose]
	return out

static func _member_color(m: ClassMemberDoc) -> Color:
	match m.kind:
		ClassMemberDoc.Kind.METHOD: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.SIGNAL: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.CONSTANT: return ThemeProvider.CONSTANT
		ClassMemberDoc.Kind.ENUM: return ThemeProvider.MEMBER
		_: return ThemeProvider.MEMBER

static func _hex(c: Color) -> String:
	return c.to_html(false)
