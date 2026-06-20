class_name SymbolCard
## Formats a resolved engine symbol into the BBCode shown in the hover panel (rich text). Pure/static.
## Mirrors the editor palette (ThemeProvider) so the floating card reads like the code under it. Member
## bodies reuse ClassDocText.member_line so the tab and the card never drift.

static func member(doc: ClassMemberDoc) -> String:
	var head := "[b][color=#%s]%s[/color].[color=#%s]%s[/color][/b]" % [
		ThemeProvider.TYPE.to_html(false), doc.declared_in,
		_member_color(doc).to_html(false), doc.member_name]
	var kind := "[color=#%s]%s[/color]" % [ThemeProvider.FG_DIM.to_html(false), doc.kind_label()]
	return "%s\n%s  [code]%s[/code]" % [head, kind, ClassDocText.member_line(doc)]

static func cls(class_str: String, chain: PackedStringArray) -> String:
	var head := "[b][color=#%s]%s[/color][/b]" % [ThemeProvider.TYPE.to_html(false), class_str]
	var kind := "[color=#%s]class[/color]" % ThemeProvider.FG_DIM.to_html(false)
	if chain.is_empty():
		return "%s\n%s" % [head, kind]
	return "%s\n%s  [code]%s[/code]" % [head, kind, " < ".join(chain)]

static func _member_color(doc: ClassMemberDoc) -> Color:
	match doc.kind:
		ClassMemberDoc.Kind.METHOD: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.SIGNAL: return ThemeProvider.FUNCTION
		ClassMemberDoc.Kind.CONSTANT: return ThemeProvider.CONSTANT
		ClassMemberDoc.Kind.ENUM: return ThemeProvider.MEMBER
		_: return ThemeProvider.MEMBER
