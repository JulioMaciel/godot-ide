class_name DocXmlSource
## Loads and parses the bundled Godot doc XML (`res://docs/classes/<Name>.xml`) into ClassDocPage /
## ClassMemberDoc. This is the authored documentation from the Godot source repo (prose + structure),
## which the engine binary itself does not carry — so it's the only offline prose source. Parsed
## pages are cached; member lookup walks the `inherits` chain. Also indexes the two global-scope docs
## (`@GlobalScope`, `@GDScript`) so bare globals (`print`, `sin`, `PI`, `OK`) resolve.
##
## Doc-XML schema notes: methods/signals carry their prose in a nested `<description>`; members and
## constants carry it as the element's own direct text. Description blocks are indented by the XML
## nesting depth — the common leading-tab prefix is stripped while relative (code) indentation is kept.

const _DIR := "res://docs/classes/"
const GLOBAL_SCOPE := "@GlobalScope"
const GLOBAL_GDSCRIPT := "@GDScript"

static var _page_cache: Dictionary[String, ClassDocPage] = {}
static var _has_cache: Dictionary[String, bool] = {}
static var _global_owner: Dictionary[String, String] = {}  # global symbol -> owning doc; built lazily

## True when a documentation file exists for `name` (engine class, builtin type, or @global doc).
static func has(name: String) -> bool:
	if name.is_empty():
		return false
	if _has_cache.has(name):
		return _has_cache[name]
	var exists := FileAccess.file_exists(_path_of(name))
	_has_cache[name] = exists
	return exists

## The parsed page for `name`, or an empty page when there's no doc file. Cached.
static func page(name: String) -> ClassDocPage:
	if _page_cache.has(name):
		return _page_cache[name]
	var p := _parse(name)
	p.chain = _build_chain(p.inherits_parent)
	_page_cache[name] = p
	return p

## Ancestors of `name` from its immediate parent up to Object (via the XML `inherits` attributes).
static func inheritance_chain(name: String) -> PackedStringArray:
	return page(name).chain

## The member `name` reachable from `cls` (own first, then up the `inherits` chain), or null.
static func member(cls: String, name: String) -> ClassMemberDoc:
	var owners: PackedStringArray = [cls]
	owners.append_array(inheritance_chain(cls))
	for owner in owners:
		var found := page(owner).find_member(name)
		if found != null:
			return found
	return null

## The class in `cls`'s chain that declares `name`, or "".
static func declaring_class(cls: String, name: String) -> String:
	var doc := member(cls, name)
	return doc.declared_in if doc != null else ""

## "@GDScript" / "@GlobalScope" if `name` is a documented global symbol (function/constant), else "".
static func global_owner(name: String) -> String:
	if _global_owner.is_empty():
		_index_globals()
	return _global_owner.get(name, "")

static func _index_globals() -> void:
	# @GDScript wins ties (print/preload/etc. are GDScript built-ins listed there).
	for owner in [GLOBAL_SCOPE, GLOBAL_GDSCRIPT]:
		if not has(owner):
			continue
		for m in page(owner).members:
			_global_owner[m.member_name] = owner

# --- Parsing ----------------------------------------------------------------

static func _path_of(name: String) -> String:
	return _DIR + name + ".xml"

static func _parse(name: String) -> ClassDocPage:
	var p := ClassDocPage.new()
	p.cls = name
	if not has(name):
		return p
	var parser := XMLParser.new()
	if parser.open(_path_of(name)) != OK:
		return p
	var pending: ClassMemberDoc = null
	var params := PackedStringArray()
	var ret := ""
	var enums: Dictionary[String, PackedStringArray] = {}  # enum name -> value names (in order)
	var sink := ""  # text routing: "" | "brief" | "class_desc" | "member_desc"
	while parser.read() == OK:
		var t := parser.get_node_type()
		if t == XMLParser.NODE_ELEMENT:
			var node := parser.get_node_name()
			var empty := parser.is_empty()
			match node:
				"class":
					p.inherits_parent = _attr(parser, "inherits")
				"brief_description":
					sink = "brief"
				"description":
					sink = "member_desc" if pending != null else "class_desc"
				"method", "constructor", "operator":
					pending = ClassMemberDoc.new()
					pending.kind = ClassMemberDoc.Kind.METHOD
					pending.member_name = _attr(parser, "name")
					pending.declared_in = name
					pending.is_static = _attr(parser, "qualifiers").contains("static")
					params = PackedStringArray()
					ret = ""
				"return":
					ret = _attr(parser, "type")
				"param":
					var pt := _attr(parser, "type")
					var part := "%s: %s" % [_attr(parser, "name"), pt] if not pt.is_empty() else _attr(parser, "name")
					var pd := _attr(parser, "default")
					if not pd.is_empty():
						part += " = " + pd
					params.append(part)
				"member":
					pending = ClassMemberDoc.new()
					pending.kind = ClassMemberDoc.Kind.PROPERTY
					pending.member_name = _attr(parser, "name")
					pending.declared_in = name
					pending.type_name = _attr(parser, "type")
					pending.signature = ": " + pending.type_name
					sink = "member_desc"
					if empty:
						p.members.append(pending)
						pending = null
						sink = ""
				"signal":
					pending = ClassMemberDoc.new()
					pending.kind = ClassMemberDoc.Kind.SIGNAL
					pending.member_name = _attr(parser, "name")
					pending.declared_in = name
					params = PackedStringArray()
				"constant":
					var en := _attr(parser, "enum")
					if not en.is_empty():
						if not enums.has(en):
							enums[en] = PackedStringArray()
						enums[en].append(_attr(parser, "name"))
					else:
						pending = ClassMemberDoc.new()
						pending.kind = ClassMemberDoc.Kind.CONSTANT
						pending.member_name = _attr(parser, "name")
						pending.declared_in = name
						pending.signature = " = " + _attr(parser, "value")
						sink = "member_desc"
						if empty:
							p.members.append(pending)
							pending = null
							sink = ""
		elif t == XMLParser.NODE_ELEMENT_END:
			match parser.get_node_name():
				"brief_description", "description":
					# Stops text capture. For a method/signal this closes its nested <description>
					# but leaves `pending` alive until the method/signal element itself closes.
					sink = ""
				"method", "constructor", "operator":
					if pending != null:
						pending.type_name = ret
						pending.signature = "(%s)" % ", ".join(params)
						if not ret.is_empty() and ret != "void":
							pending.signature += " -> " + ret
						p.members.append(pending)
						pending = null
				"signal":
					if pending != null:
						pending.signature = "(%s)" % ", ".join(params)
						p.members.append(pending)
						pending = null
				"member", "constant":
					if pending != null:
						p.members.append(pending)
						pending = null
					sink = ""
		elif t == XMLParser.NODE_TEXT and sink != "":
			var chunk := parser.get_node_data()
			match sink:
				"brief": p.brief += chunk
				"class_desc": p.description += chunk
				"member_desc":
					if pending != null:
						pending.description += chunk
	for en in enums:
		var e := ClassMemberDoc.new()
		e.kind = ClassMemberDoc.Kind.ENUM
		e.member_name = en
		e.declared_in = name
		e.signature = " { %s }" % ", ".join(enums[en])
		p.members.append(e)
	p.brief = _clean(p.brief)
	p.description = _clean(p.description)
	for m in p.members:
		m.description = _clean(m.description)
	return p

## Walks `parent` up its chain (parsing each ancestor's `inherits`) to Object.
static func _build_chain(parent: String) -> PackedStringArray:
	var out := PackedStringArray()
	var current := parent
	var guard := 0
	while not current.is_empty() and guard < 64:
		out.append(current)
		current = _parse_inherits_only(current)
		guard += 1
	return out

## Cheap read of just the `inherits` attribute of a class.
static func _parse_inherits_only(name: String) -> String:
	if _page_cache.has(name):
		return _page_cache[name].inherits_parent
	if not has(name):
		return ""
	var parser := XMLParser.new()
	if parser.open(_path_of(name)) != OK:
		return ""
	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT and parser.get_node_name() == "class":
			return _attr(parser, "inherits")
	return ""

static func _attr(parser: XMLParser, key: String) -> String:
	return parser.get_named_attribute_value_safe(key)

## Strips the common leading-tab indentation the XML adds (so a doc block reads flush-left) while
## preserving relative indentation inside it (code blocks). Also trims surrounding blank lines.
static func _clean(text: String) -> String:
	if text.is_empty():
		return ""
	var lines := text.split("\n")
	var min_tabs := 1 << 30
	for line in lines:
		if line.strip_edges().is_empty():
			continue
		var n := 0
		while n < line.length() and line[n] == "\t":
			n += 1
		min_tabs = mini(min_tabs, n)
	if min_tabs == (1 << 30):
		min_tabs = 0
	var out := PackedStringArray()
	for line in lines:
		out.append(line.substr(min_tabs))
	return "\n".join(out).strip_edges()
