class_name ClassDocText
## Renders a ClassDocPage into the plain text shown in the read-only documentation tab — GDScript-ish
## so the editor's own syntax highlighter colours it (keywords, types). Pure/static. `member_line`
## is the single source of truth for how one member reads; the hover card (SymbolCard) reuses it.

## Order the member sections appear in the rendered page.
const _SECTIONS: Array = [
	[ClassMemberDoc.Kind.PROPERTY, "Properties"],
	[ClassMemberDoc.Kind.METHOD, "Methods"],
	[ClassMemberDoc.Kind.SIGNAL, "Signals"],
	[ClassMemberDoc.Kind.CONSTANT, "Constants"],
	[ClassMemberDoc.Kind.ENUM, "Enums"],
]

static func render(page: ClassDocPage) -> String:
	var out: PackedStringArray = []
	out.append("# " + page.cls)
	if not page.chain.is_empty():
		out.append("# Inherits: " + " < ".join(page.chain))
	if not ClassDocIndex.exists(page.cls):
		out.append("#")
		out.append("# (no engine class named '%s')" % page.cls)
		return "\n".join(out)
	for section in _SECTIONS:
		_render_section(out, page, section[0], section[1])
	return "\n".join(out)

static func _render_section(out: PackedStringArray, page: ClassDocPage, kind: ClassMemberDoc.Kind, title: String) -> void:
	var members := page.members_of_kind(kind)
	if members.is_empty():
		return
	out.append("")
	out.append("# ── %s ──" % title)
	var current_owner := page.cls
	for m in members:
		# Members inherited from an ancestor get a "from X" divider so their origin is visible.
		if m.declared_in != current_owner:
			current_owner = m.declared_in
			out.append("")
			out.append("# from %s" % current_owner)
		out.append(member_line(m))

## One member as a GDScript-ish declaration line: `func name(...) -> Ret`, `var name: Type`,
## `signal name(...)`, `const NAME = value`, `enum Name { A, B }`. Shared by the tab + hover card.
static func member_line(d: ClassMemberDoc) -> String:
	match d.kind:
		ClassMemberDoc.Kind.METHOD:
			return "%sfunc %s%s" % ["static " if d.is_static else "", d.member_name, d.signature]
		ClassMemberDoc.Kind.PROPERTY:
			return "var %s%s" % [d.member_name, d.signature]
		ClassMemberDoc.Kind.SIGNAL:
			return "signal %s%s" % [d.member_name, d.signature]
		ClassMemberDoc.Kind.CONSTANT:
			return "const %s%s" % [d.member_name, d.signature]
		ClassMemberDoc.Kind.ENUM:
			return "enum %s%s" % [d.member_name, d.signature]
		_:
			return d.member_name
