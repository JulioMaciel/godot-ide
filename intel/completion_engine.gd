class_name CompletionEngine
extends RefCounted
## Orchestrates in-process completion. For a member access it resolves the receiver
## expression as a chain (`a.b().c`), walking the type of each hop, then lists the
## members of the final type. Enums resolve to their values (`GE.DIRECTION.SOUTH`),
## and `var x: Type =` offers the declared type's members. Types come from ClassDB,
## built-in tables, and the current/other documents (read from live buffers).

const _IMPLICIT_BASE := "RefCounted"

# A chain expression ending in `.partialWord` at the caret; group 1 is the chain.
static var _re_chain := RegEx.create_from_string(
	"((?:[A-Za-z_]\\w*(?:\\([^()]*\\))?)(?:\\s*\\.\\s*[A-Za-z_]\\w*(?:\\([^()]*\\))?)*)\\s*\\.\\s*\\w*$")
static var _re_ident := RegEx.create_from_string("^[A-Za-z_]\\w*")
# `: Type =` with the caret right after `=` (nothing typed yet) — enum auto-insert.
static var _re_assign_empty := RegEx.create_from_string(":\\s*([A-Za-z_][\\w.]*)\\s*=\\s*$")
# Type-hint positions (only types are valid GDScript here): `var x: |`, param `: |`,
# and return `-> |`. The partial after must be a bare word (no dot -> use chain).
static var _re_type_decl := RegEx.create_from_string("\\b(?:var|const)\\s+\\w+\\s*:\\s*\\w*$")
static var _re_type_param := RegEx.create_from_string("[(,]\\s*\\w+\\s*:\\s*\\w*$")
static var _re_type_return := RegEx.create_from_string("->\\s*\\w*$")
# An untyped/inferred `var|const NAME (:=|=) RHS` (with optional annotations). NOT a
# `NAME: Type = ...` (already typed). g1=indent+annotations, g2=var/const, g3=name, g4=RHS.
static var _re_untyped_decl := RegEx.create_from_string("^(\\s*(?:@\\w+(?:\\s*\\([^)]*\\))?\\s+)*)(var|const)\\s+([A-Za-z_]\\w*)\\s*(?::=|=)\\s*(.+)$")
# A pure identifier/member/call chain (no operators) — safe to type-resolve.
static var _re_clean_chain := RegEx.create_from_string("^[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?(?:\\s*\\.\\s*[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?)*$")
static var _re_int := RegEx.create_from_string("^-?(?:0x[0-9A-Fa-f_]+|0b[01_]+|\\d[\\d_]*)$")
static var _re_float := RegEx.create_from_string("^-?(?:\\d[\\d_]*\\.\\d*|\\.\\d[\\d_]*|\\d[\\d_]*\\.?\\d*[eE][+-]?\\d+)$")
static var _re_ctor := RegEx.create_from_string("^([A-Za-z_]\\w*)\\s*\\(")
static var _re_new := RegEx.create_from_string("^([A-Za-z_][\\w.]*)\\.new\\s*\\(")
# A `match <subject>:` header line; group 1 is the subject expression.
static var _re_match_header := RegEx.create_from_string("^\\s*match\\s+(.+):\\s*$")
# A `func name(` declaration line; group 1 is the function name (for the enclosing-func lookup).
static var _re_func_decl := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+([A-Za-z_]\\w*)\\s*\\(")
# The trailing identifier of a region (the called function's name, before its `(`).
static var _re_trailing_ident := RegEx.create_from_string("([A-Za-z_]\\w*)$")
# The caret sits in an `await <operand>` — the operand so far is a clean identifier/member chain
# (no operators have ended it). Drives signal-first completion (you await a signal, not a property).
static var _re_await_operand := RegEx.create_from_string("\\bawait\\s+[\\w.()\\s]*$")
# A declaration context: the partial word is the first (and only) token on its line — optional indent
# before it, nothing else. Where overridable-method stubs are offered (you override at the class body,
# not mid-expression). The stub inserts its own `func` keyword, so a `func ` already on the line would
# double it — hence the word must stand alone (type `_process`, not `func _process`).
static var _re_decl_context := RegEx.create_from_string("^\\s*\\w*$")
# A postfix context: the whole line (after indent) is a clean trailing chain ending in `.partial`
# (`velocity.length().if`). Postfix templates rewrite the entire statement, so they're only offered
# when the chain IS the statement — not mid-expression (`x = velocity.if` must not match).
static var _re_postfix_context := RegEx.create_from_string(
	"^\\s*[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?(?:\\s*\\.\\s*[A-Za-z_]\\w*(?:\\s*\\([^()]*\\))?)*\\s*\\.\\s*\\w*$")

var _project_index := ProjectClassIndex.new()
var _static_pool: Array[CompletionItem] = []
var _text_provider := Callable()

## When true, `_`-prefixed members are hidden on external receivers (still shown for the
## script's own members via `self.`/global completion). The shell syncs this from Settings.
var hide_private_members: bool = true

## When true, a class-body declaration context offers overridable engine virtual-method stubs
## (`_ready`, `_process`, …) as completions. The shell syncs this from Settings.
var offer_override_completions: bool = true

## When true, a statement-start chain offers postfix templates (`expr.if` → `if expr:`). The shell
## syncs this from Settings.
var offer_postfix_completions: bool = true

func set_text_provider(provider: Callable) -> void:
	_text_provider = provider

func set_project(root_dir: String) -> void:
	_project_index.build(root_dir)

func refresh_file(path: String, text: String) -> void:
	_project_index.update_file(path, text)

func project_class_names() -> PackedStringArray:
	return _project_index.class_names()

## Project classes that are generated string-enum holders (for dedicated strenum colouring).
func strenum_class_names() -> PackedStringArray:
	return _project_index.strenum_names()

## Qualified inner string-enum holders (`Enums.Quality`) — the return-type picker lists these
## alongside top-level holders (both map to the `StringName` type).
func inner_strenum_names() -> PackedStringArray:
	return _project_index.inner_strenum_names()

## Names that get the dedicated string-enum colour in the editor: top-level holder class names plus
## the leaf names of inner-class holders (`Enums.Quality` → `Quality`). Whole-word keyword colouring
## can't see the container, so the leaf is coloured — same behaviour/limitation as a top-level holder.
func strenum_highlight_names() -> PackedStringArray:
	var names := _project_index.strenum_names()
	for qualified in _project_index.inner_strenum_names():
		var leaf := _leaf_of(qualified)
		if not (leaf in names):
			names.append(leaf)
	return names

## The project `class_name` declared in `path`, or "" when the file declares none.
func class_name_at_path(path: String) -> String:
	return _project_index.class_name_of_path(path)

## True when the class declared in `path` is a generated string-enum holder.
func is_strenum_path(path: String) -> bool:
	var declared := _project_index.class_name_of_path(path)
	return not declared.is_empty() and _project_index.is_strenum(declared)

## True when `name` is a project `class_name` (a global, uniquely-named symbol — safe to
## rename project-wide). Used by F2 to choose project-wide vs current-file scope.
func is_project_class(name: String) -> bool:
	return not _project_index.path_of(name).is_empty()

## Kinds the editor context menu cares about (drives which colour targets / convert actions show).
enum TokenCategory { IDENTIFIER, BUILTIN_TYPE, NUMERIC_TYPE, USER_CLASS, TRAIT, ENUM }

## Classifies the identifier under the caret. `trait_names` is supplied by the shell (the engine has
## no trait index). Returns {name, category} — name "" when there's no identifier there.
func classify_token(text: String, line: int, column: int, trait_names: PackedStringArray) -> Dictionary:
	var name := symbol_at(text, line, column)
	var category := TokenCategory.IDENTIFIER
	if not name.is_empty():
		if name in GdScriptLexicon.BUILTIN_TYPES:
			category = TokenCategory.NUMERIC_TYPE if (name == "int" or name == "float") else TokenCategory.BUILTIN_TYPE
		elif name in trait_names:
			category = TokenCategory.TRAIT
		elif DocumentScanner.enum_values(text).has(name):
			category = TokenCategory.ENUM
		elif is_project_class(name):
			category = TokenCategory.USER_CLASS
	return {name = name, category = category}

## The identifier under/adjacent to the caret (for rename / go-to). "" when none.
func symbol_at(text: String, line: int, column: int) -> String:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return ""
	var line_text: String = lines[line]
	return _identifier_at(line_text, mini(column, line_text.length()))

func complete(text: String, line: int, column: int) -> Array[CompletionItem]:
	var prefix_region := _line_prefix(text, line, column)
	if _is_type_position(prefix_region):
		return _dedup(_type_completions(text))
	var in_await := _re_await_operand.search(prefix_region) != null
	var chain := _chain_expression(prefix_region)
	if not chain.is_empty():
		var members := _chain_completions(text, chain)
		# `await receiver.` → you await a signal, so surface only signals (unless the type has none,
		# in which case fall back to the full member list rather than blanking the popup).
		if in_await:
			var signals := _only_signals(members)
			if not signals.is_empty():
				members = signals
		# A statement-start chain (`expr.`) also offers postfix templates (`expr.if` → `if expr:`),
		# ranked after the real members.
		elif offer_postfix_completions and _re_postfix_context.search(prefix_region) != null:
			members.append_array(_postfix_items())
		return _dedup(members)
	# Bare-word (global) position. Rank context-constrained options first: an `await ` operand's
	# signals, then a strenum-bound call argument (Enums.Quality.Rare), then `match <enum>:` cases,
	# then overridable virtual-method stubs (class-body declaration context), then global symbols.
	var items: Array[CompletionItem] = []
	if in_await:
		items.append_array(_await_signal_items(text))
	items.append_array(_argument_strenum_items(text, _argument_context(prefix_region)))
	items.append_array(_match_case_completions(text, line, column))
	if offer_override_completions and _re_decl_context.search(prefix_region) != null:
		items.append_array(_override_items(text))
	items.append_array(_global_completions(text))
	return _dedup(items)

## Override-stub completions for the script's overridable virtual methods (the engine hooks of its
## native ancestor) that aren't already defined in this document. Each item's `insert_text` is the
## full typed `func` stub; the editor commits it as a re-indented multi-line insert (DETAIL_OVERRIDE).
func _override_items(text: String) -> Array[CompletionItem]:
	var ancestor := _native_ancestor(_self_base(text))
	if ancestor.is_empty():
		return []
	var defined := _defined_func_names(text)
	var out: Array[CompletionItem] = []
	for spec in OverrideMethodSource.specs(ClassDbIndex.virtual_methods_of(ancestor), defined):
		var item := CompletionItem.new(spec["name"], CompletionItem.Kind.FUNCTION,
			CompletionItem.DETAIL_OVERRIDE, "", CompletionItem.LOC_USER)
		item.insert_text = spec["insert_text"]
		out.append(item)
	return out

## Postfix template options (`if`, `for`, `var`, …), ranked last in the chain popup. Each carries a
## SENTINEL-prefixed `insert_text` so the editor recognises it and rewrites the line instead of doing
## a plain word-replace. The receiver is recovered from the line at commit time, so the items are
## context-free here.
func _postfix_items() -> Array[CompletionItem]:
	var out: Array[CompletionItem] = []
	for id in PostfixTemplate.ids():
		var item := CompletionItem.new(id, CompletionItem.Kind.KEYWORD, CompletionItem.DETAIL_POSTFIX,
			"", CompletionItem.LOC_NATIVE + 256)
		item.insert_text = PostfixTemplate.SENTINEL + id
		out.append(item)
	return out

## The names of functions already declared anywhere in the document (so an already-overridden
## virtual isn't offered again).
func _defined_func_names(text: String) -> PackedStringArray:
	var names := PackedStringArray()
	for item in DocumentScanner.local_symbols(text):
		if item.kind == CompletionItem.Kind.FUNCTION:
			names.append(item.text)
	return names

## Awaitable suggestions ranked at the head of a bare `await ` operand: this script's own + inherited
## signals, plus the ubiquitous `get_tree().create_timer(0.0).timeout`. Global symbols still follow
## (so `await some_coroutine()` stays reachable).
func _await_signal_items(text: String) -> Array[CompletionItem]:
	var items := _only_signals(_self_completions(text))
	var timer := CompletionItem.new("get_tree().create_timer(0.0).timeout",
		CompletionItem.Kind.SIGNAL, "timer", "", CompletionItem.LOC_USER)
	items.append(timer)
	return items

## Keeps only SIGNAL-kind items (used to constrain completion inside an `await` operand).
func _only_signals(items: Array[CompletionItem]) -> Array[CompletionItem]:
	var out: Array[CompletionItem] = []
	for item in items:
		if item.kind == CompletionItem.Kind.SIGNAL:
			out.append(item)
	return out

## When the caret is right after `=` in `var x: <EnumType> =`, returns the qualified
## enum type to auto-insert (`GE.DIRECTION`) so the user only picks the value; "" if
## the context is not an enum assignment.
func enum_assignment_type(text: String, line: int, column: int) -> String:
	var prefix_region := _line_prefix(text, line, column)
	var m := _re_assign_empty.search(prefix_region)
	if m == null:
		return ""
	var type_expr := _resolve_type_expression(text, m.get_string(1))
	if type_expr.contains(".") and not _all_members(type_expr).is_empty():
		return type_expr
	return ""

# --- Go to definition -------------------------------------------------------

## Resolves the identifier under the caret to its declaration: {path, line} or {} when
## not found (e.g. an engine/native member with no project source). Handles member access
## (`receiver.member` via type resolution), project `class_name`s, current-doc declarations,
## and members inherited from a user base class.
func locate_definition(text: String, current_path: String, line: int, column: int) -> Dictionary:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return {}
	var line_text: String = lines[line]
	var caret := mini(column, line_text.length())
	var word := _identifier_at(line_text, caret)
	if word.is_empty():
		return {}
	var start := caret - _ident_start_offset(line_text, caret)
	var before := line_text.substr(0, start).rstrip(" \t")
	if before.ends_with("."):
		var receiver := _chain_expression(before)  # trailing chain only (ignores `var x := ` etc.)
		if receiver == "self":
			var self_line := _decl_line(text, word)
			return {path = current_path, line = self_line} if self_line >= 0 else _locate_member(_self_base(text), word)
		var receiver_type := _expression_type(text, receiver)
		return _locate_member(receiver_type, word) if not receiver_type.is_empty() else {}
	# Bare identifier: project class, then current doc, then inherited self-member.
	var class_path := _project_index.path_of(word)
	if not class_path.is_empty():
		return {path = class_path, line = maxi(_decl_line(_source_text(class_path), word), 0)}
	var local_line := _decl_line(text, word)
	if local_line >= 0:
		return {path = current_path, line = local_line}
	return _locate_member(_self_base(text), word)

## Walks a user type and its bases for the source file that declares `member`.
func _locate_member(type_name: String, member: String) -> Dictionary:
	if type_name.contains("."):
		return _locate_inner_member(type_name, member)
	var current := type_name
	var visited: Dictionary[String, bool] = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		var path := _project_index.path_of(current)
		if path.is_empty():
			return {}  # engine/native type — no project source to open
		var source := _source_text(path)
		var decl := _decl_line(source, member)
		if decl >= 0:
			return {path = path, line = decl}
		current = DocumentScanner.extends_base(source)
		if current.is_empty():
			current = _IMPLICIT_BASE
	return {}

## Locates a member of an inner-class string-enum ("Container.Inner") within the container's file.
func _locate_inner_member(qualified: String, member: String) -> Dictionary:
	var parts := qualified.split(".")
	if parts.size() != 2:
		return {}
	var path := _project_index.path_of(parts[0])
	if path.is_empty():
		return {}
	var line := DocumentScanner.inner_member_line(_source_text(path), parts[1], member)
	return {path = path, line = line} if line >= 0 else {}

# --- Native (engine) documentation target -----------------------------------

## Resolves the identifier under the caret to a documentation target: `{cls, member}` (member "" for
## a bare type name), or `{}` when it isn't a documented engine symbol. Covers engine classes, builtin
## types (String, Vector2, …) and global functions/constants (print, sin, PI) — anything the bundled
## Godot doc XML carries. Complements `locate_definition`: the shell tries project source first, then
## this (for the doc tab + hover). Members resolve to their *declaring* class so F12 opens the owner.
func native_symbol_at(text: String, _current_path: String, line: int, column: int) -> Dictionary:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return {}
	var line_text: String = lines[line]
	var caret := mini(column, line_text.length())
	var word := _identifier_at(line_text, caret)
	if word.is_empty():
		return {}
	var start := caret - _ident_start_offset(line_text, caret)
	var before := line_text.substr(0, start).rstrip(" \t")
	if before.ends_with("."):
		var receiver := _chain_expression(before)  # trailing chain only (ignores `var x := ` etc.)
		var receiver_type := _self_base(text) if receiver == "self" else _expression_type(text, receiver)
		var doc_type := receiver_type if DocXmlSource.has(receiver_type) else _native_ancestor(receiver_type)
		if doc_type.is_empty():
			return {}
		var declarer := DocXmlSource.declaring_class(doc_type, word)
		if not declarer.is_empty():
			return {cls = declarer, member = word}
		return {cls = doc_type, member = word}  # member undocumented — still open the type's page
	# A bare type name (engine class or builtin) used as a type / value: open its page directly.
	if not _project_index.path_of(word).is_empty():
		return {}  # project class — F12 already handled it via locate_definition
	if DocXmlSource.has(word):
		return {cls = word, member = ""}
	# A bare global function / constant (print, sin, PI, OK, …).
	var owner := DocXmlSource.global_owner(word)
	if not owner.is_empty():
		return {cls = owner, member = word}
	# A bare identifier that's a member inherited from this script's native base class.
	if _decl_line(text, word) < 0:
		var declarer := DocXmlSource.declaring_class(_native_ancestor(_self_base(text)), word)
		if not declarer.is_empty():
			return {cls = declarer, member = word}
	return {}

## Resolves the bare identifier under (line, column) to a project value-symbol descriptor for the hover
## card: {name, kind, type, value}. `kind` ∈ "variable"/"constant"/"parameter"; `type` is the resolved
## type ("" when undeclared/uninferrable); `value` is a constant's initializer ("" otherwise). Returns
## {} when there's no identifier, it's part of a member chain (native_symbol_at owns those), or it isn't
## a known local var/const/param. Complements native_symbol_at — the shell falls back here for the
## locals the engine docs don't cover.
func local_symbol_at(text: String, line: int, column: int) -> Dictionary:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return {}
	var line_text: String = lines[line]
	var caret := mini(column, line_text.length())
	var word := _identifier_at(line_text, caret)
	if word.is_empty():
		return {}
	var start := caret - _ident_start_offset(line_text, caret)
	var before := line_text.substr(0, start).rstrip(" \t")
	if before.ends_with("."):
		return {}  # member access — native_symbol_at / chain resolution owns it
	var param := _param_symbol(text, line, word)
	if not param.is_empty():
		return param
	return _decl_symbol(text, word)

## {name, kind:"parameter", type, value:""} when `name` is a typed parameter of the function enclosing
## `line`, else {}. Untyped params yield {} (there's no type to show).
func _param_symbol(text: String, line: int, name: String) -> Dictionary:
	var func_name := _enclosing_func_name(text, line)
	if func_name.is_empty():
		return {}
	for param in DocumentScanner.func_params(text, func_name):
		if param.name == name and not String(param.type).is_empty():
			return {name = name, kind = "parameter", type = param.type, value = ""}
	return {}

## The name of the nearest `func` at or above `line` (the function whose body contains the hover), or "".
func _enclosing_func_name(text: String, line: int) -> String:
	var lines := text.split("\n")
	var i := mini(line, lines.size() - 1)
	while i >= 0:
		var m := _re_func_decl.search(lines[i])
		if m != null:
			return m.get_string(1)
		i -= 1
	return ""

## {name, kind, type, value, doc} for a `var`/`const` declaration of `name`, or {}. `type` is the
## explicit hint or the inferred initializer type ("" if neither resolves); `value` is a constant's
## initializer; `doc` is the `##` comment above the declaration.
func _decl_symbol(text: String, name: String) -> Dictionary:
	var head := "^\\s*(?:@\\w+(?:\\([^)]*\\))?\\s+)*(?:static\\s+)?(var|const)\\s+" + name
	var re_typed := RegEx.create_from_string(head + "\\s*:\\s*([A-Za-z_][\\w.]*)")
	var re_assign := RegEx.create_from_string(head + "\\s*(?::=|=)\\s*(.+)$")
	var re_bare := RegEx.create_from_string(head + "\\b")
	var lines := text.split("\n")
	for i in lines.size():
		var raw: String = lines[i]
		var mt := re_typed.search(raw)
		if mt != null:
			return {name = name, kind = _value_kind(mt.get_string(1)), type = mt.get_string(2), value = "", doc = _doc_comment_above(lines, i)}
		var ma := re_assign.search(raw)
		if ma != null:
			var rhs := ma.get_string(2).strip_edges()
			var value := rhs if ma.get_string(1) == "const" else ""
			return {name = name, kind = _value_kind(ma.get_string(1)), type = infer_type(text, rhs), value = value, doc = _doc_comment_above(lines, i)}
		var mb := re_bare.search(raw)
		if mb != null:
			return {name = name, kind = _value_kind(mb.get_string(1)), type = "", value = "", doc = _doc_comment_above(lines, i)}
	return {}

func _value_kind(keyword: String) -> String:
	return "constant" if keyword == "const" else "variable"

## The contiguous `##` doc-comment block immediately above `decl_line`, joined into one flowing string
## (markers stripped), or "" when there's none. Drives the hover card's prose, like an engine doc card.
func _doc_comment_above(lines: PackedStringArray, decl_line: int) -> String:
	var docs := PackedStringArray()
	var i := decl_line - 1
	while i >= 0:
		var stripped := lines[i].strip_edges()
		if not stripped.begins_with("##"):
			break
		docs.insert(0, stripped.substr(2).strip_edges())
		i -= 1
	return " ".join(docs)

## Resolves a member access `receiver.member` under (line, column) to a **project** member descriptor
## {name, kind, type, value, owner} — a user-declared field/method/const/signal/enum on the receiver's
## project type (or a project ancestor). Returns {} for a bare identifier, an engine receiver, or an
## engine member (those keep their rich doc card via native_symbol_at). The shell tries this first so a
## user member wins over native_symbol_at's pre-existing "point at the native base" fallback.
func member_symbol_at(text: String, line: int, column: int) -> Dictionary:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return {}
	var line_text: String = lines[line]
	var caret := mini(column, line_text.length())
	var word := _identifier_at(line_text, caret)
	if word.is_empty():
		return {}
	var start := caret - _ident_start_offset(line_text, caret)
	var before := line_text.substr(0, start).rstrip(" \t")
	if not before.ends_with("."):
		return {}  # not a member access
	var receiver := _chain_expression(before)
	if receiver.is_empty():
		return {}
	if receiver == "self":
		# Own (current-file) members first, then up the extends chain.
		var own := _member_descriptor(DocumentScanner.top_level_symbols(text), word, DocumentScanner.declared_class_name(text))
		if not own.is_empty():
			own["doc"] = _doc_comment_above(text.split("\n"), _decl_line(text, word))
			return own
		return _project_member(_self_base(text), word)
	var receiver_type := _expression_type(text, receiver)
	return _project_member(receiver_type, word) if not receiver_type.is_empty() else {}

## A descriptor for `member` when it's declared by the project type `type_name` (or a project ancestor)
## — i.e. user code. {} once the walk reaches an engine base (native_symbol_at owns engine members).
func _project_member(type_name: String, member: String) -> Dictionary:
	var current := type_name
	var visited: Dictionary[String, bool] = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		var path := _project_index.path_of(current)
		if path.is_empty():
			return {}  # engine/native base — not a project member
		var source := _source_text(path)
		var hit := _member_descriptor(DocumentScanner.top_level_symbols(source), member, current)
		if not hit.is_empty():
			hit["doc"] = _doc_comment_above(source.split("\n"), _decl_line(source, member))
			return hit
		current = DocumentScanner.extends_base(source)
		if current.is_empty():
			current = _IMPLICIT_BASE
	return {}

## Finds `member` among `members`, returning {name, kind, type, value, owner} or {} when absent.
func _member_descriptor(members: Array[CompletionItem], member: String, owner: String) -> Dictionary:
	for item in members:
		if item.text == member:
			return {name = member, kind = _member_kind_label(item.kind), type = item.type_name, value = "", owner = owner}
	return {}

func _member_kind_label(kind: int) -> String:
	match kind:
		CompletionItem.Kind.FUNCTION: return "method"
		CompletionItem.Kind.CONSTANT: return "constant"
		CompletionItem.Kind.SIGNAL: return "signal"
		CompletionItem.Kind.ENUM: return "enum"
		CompletionItem.Kind.CLASS: return "class"
		_: return "variable"

# --- Signature help (parameter hints inside a call) -------------------------

## Resolves the call enclosing the caret to a signature descriptor for the help popup:
## {name, params: Array[{name, type}], return_type, active}. {} when the caret isn't inside a
## `name(...)` argument list, or the called function (a user/project/self function) can't be resolved.
## Engine-method signatures aren't covered yet — only GDScript source functions.
func signature_at(text: String, line: int, column: int) -> Dictionary:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return {}
	var ctx := _call_context(lines[line], column)
	if ctx.is_empty():
		return {}
	var sig := _resolve_function(text, ctx.receiver, ctx.name)
	if sig.is_empty():
		return {}
	var params: Array[Dictionary] = sig.params
	return {name = ctx.name, params = params, return_type = sig.return_type,
		active = clampi(ctx.active, 0, maxi(0, params.size() - 1))}

## The innermost call enclosing `column` on `line_text`: {name, receiver, active} or {} when the nearest
## unclosed bracket left of the caret isn't a call paren. A forward scan skips string / `#`-comment
## regions so their parens/commas don't miscount the active argument.
func _call_context(line_text: String, column: int) -> Dictionary:
	var limit := mini(column, line_text.length())
	var open_stack: Array[Dictionary] = []
	var in_str := false
	var quote := ""
	for i in limit:
		var ch := line_text[i]
		if in_str:
			if ch == quote:
				in_str = false
		elif ch == "\"" or ch == "'":
			in_str = true
			quote = ch
		elif ch == "#":
			break
		elif ch == "(" or ch == "[" or ch == "{":
			open_stack.append({ch = ch, commas = 0, pos = i})
		elif ch == ")" or ch == "]" or ch == "}":
			if not open_stack.is_empty():
				open_stack.pop_back()
		elif ch == "," and not open_stack.is_empty():
			open_stack[open_stack.size() - 1].commas += 1
	if open_stack.is_empty():
		return {}
	var top: Dictionary = open_stack[open_stack.size() - 1]
	if top.ch != "(":
		return {}  # innermost open bracket is a [ or { literal, not a call
	var region := line_text.substr(0, top.pos).rstrip(" \t")
	var nm := _re_trailing_ident.search(region)
	if nm == null:
		return {}  # no callable name before the `(` (e.g. a grouping paren)
	return {name = nm.get_string(1), receiver = _chain_expression(region), active = top.commas}

## {params, return_type} for the function `name` called on `receiver` ("" = bare/self), or {}.
func _resolve_function(text: String, receiver: String, name: String) -> Dictionary:
	if receiver.is_empty():
		var here := _current_file_func(text, name)
		return here if not here.is_empty() else _project_func(_self_base(text), name)
	var receiver_type := _self_base(text) if receiver == "self" else _expression_type(text, receiver)
	return _project_func(receiver_type, name) if not receiver_type.is_empty() else {}

func _current_file_func(text: String, name: String) -> Dictionary:
	if not DocumentScanner.has_func(text, name):
		return {}
	return {params = DocumentScanner.func_params(text, name), return_type = DocumentScanner.func_return_type(text, name)}

## Walks a project type and its project ancestors for the file declaring `func name`. {} once the walk
## reaches an engine base (engine-method signatures aren't covered yet).
func _project_func(type_name: String, name: String) -> Dictionary:
	var current := type_name
	var visited: Dictionary[String, bool] = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		var path := _project_index.path_of(current)
		if path.is_empty():
			return {}
		var source := _source_text(path)
		if DocumentScanner.has_func(source, name):
			return {params = DocumentScanner.func_params(source, name), return_type = DocumentScanner.func_return_type(source, name)}
		current = DocumentScanner.extends_base(source)
		if current.is_empty():
			current = _IMPLICIT_BASE
	return {}

## True when `name` is an engine class (ClassDB) that isn't shadowed by a project `class_name`.
func _is_native_class(name: String) -> bool:
	return not name.is_empty() and ClassDB.class_exists(name) and _project_index.path_of(name).is_empty()

## Walks `type_name` up its `extends` chain to the first native (engine) class, or "" if none.
## A project class hops to its declared base; a native class is returned as-is.
func _native_ancestor(type_name: String) -> String:
	var current := type_name
	var visited: Dictionary[String, bool] = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		if _is_native_class(current):
			return current
		var path := _project_index.path_of(current)
		if path.is_empty():
			return ""
		current = DocumentScanner.extends_base(_source_text(path))
		if current.is_empty():
			current = _IMPLICIT_BASE
	return ""

## First line declaring `name` (var/const/func/signal/enum/class[_name]), or -1.
func _decl_line(source: String, name: String) -> int:
	var re := RegEx.create_from_string(
		"^\\s*(?:@\\w+(?:\\([^)]*\\))?\\s+)*(?:static\\s+)?(?:var|const|func|signal|enum|class_name|class)\\s+" + name + "\\b")
	var lines := source.split("\n")
	for i in lines.size():
		if re.search(lines[i]) != null:
			return i
	return -1

## The identifier spanning the caret column (word under/adjacent to the caret).
func _identifier_at(line_text: String, column: int) -> String:
	var start := column - _ident_start_offset(line_text, column)
	var end := column
	while end < line_text.length() and _is_ident_char(line_text[end]):
		end += 1
	return line_text.substr(start, end - start)

func _ident_start_offset(line_text: String, column: int) -> int:
	var offset := 0
	while column - offset > 0 and _is_ident_char(line_text[column - offset - 1]):
		offset += 1
	return offset

func _is_ident_char(ch: String) -> bool:
	return ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")

# --- Auto type-by-value -----------------------------------------------------

## Returns an explicitly-typed rewrite of an untyped/inferred `var|const` line, or ""
## if it isn't such a declaration or the value's type can't be confidently inferred.
func rewrite_untyped_declaration(text: String, line: String) -> String:
	var m := _re_untyped_decl.search(line)
	if m == null:
		return ""
	var rhs := m.get_string(4).strip_edges()
	var inferred := infer_type(text, rhs)
	if inferred.is_empty():
		return ""
	return "%s%s %s: %s = %s" % [m.get_string(1), m.get_string(2), m.get_string(3), inferred, rhs]

## The inferred type of an untyped/inferred `var|const NAME (:=|=) RHS` line, or "" when it isn't such a
## declaration or the type can't be confidently inferred. Drives the non-invasive inlay type hint —
## the read-only sibling of rewrite_untyped_declaration (which edits the line in place instead).
func inferred_decl_type(text: String, line: String) -> String:
	var m := _re_untyped_decl.search(line)
	return infer_type(text, m.get_string(4).strip_edges()) if m != null else ""

## Best-effort type of an initializer: literals, `Type(...)`/`Type.new()`, and clean
## identifier/member/call chains. "" when ambiguous (operators, indexing, comments…).
func infer_type(text: String, expr: String) -> String:
	var e := expr.strip_edges()
	if e.is_empty():
		return ""
	var literal := _literal_type(e)
	if not literal.is_empty():
		return literal
	var new_m := _re_new.search(e)
	if new_m != null:
		return new_m.get_string(1)
	var ctor := _re_ctor.search(e)
	if ctor != null and _is_type_name(ctor.get_string(1)):
		return ctor.get_string(1)
	if _re_clean_chain.search(e) != null:
		return _expression_type(text, e)
	return ""

func _is_type_name(name: String) -> bool:
	return ClassDB.class_exists(name) or BuiltinTypeMembers.has_type(name) \
		or name in GdScriptLexicon.BUILTIN_TYPES or not _project_index.path_of(name).is_empty()

func _literal_type(e: String) -> String:
	if e == "true" or e == "false":
		return "bool"
	if e.begins_with("&\"") or e.begins_with("&'"):
		return "StringName"
	if e.begins_with("^\"") or e.begins_with("^'"):
		return "NodePath"
	if (e.begins_with("\"") and e.ends_with("\"")) or (e.begins_with("'") and e.ends_with("'")):
		return "String"
	if e.begins_with("[") and e.ends_with("]"):
		return "Array"
	if e.begins_with("{") and e.ends_with("}"):
		return "Dictionary"
	if _re_float.search(e) != null:
		return "float"
	if _re_int.search(e) != null:
		return "int"
	return ""

func _expression_type(text: String, expr: String) -> String:
	var segments := _split_chain(expr)
	if segments.is_empty():
		return ""
	var current := _resolve_head_type(text, segments[0])
	for i in range(1, segments.size()):
		if current.is_empty():
			return ""
		current = _type_of_member(current, segments[i])
	return current

# --- Type-hint completion (after `:` / `->`, only types are valid) -----------

func _is_type_position(prefix_region: String) -> bool:
	return _re_type_decl.search(prefix_region) != null \
		or _re_type_param.search(prefix_region) != null \
		or _re_type_return.search(prefix_region) != null

func _type_completions(text: String) -> Array[CompletionItem]:
	var items: Array[CompletionItem] = []
	# Current-document enums are valid type hints in-file (`var x: MyEnum`); rank them first.
	for enum_name in DocumentScanner.enum_values(text):
		items.append(CompletionItem.new(enum_name, CompletionItem.Kind.ENUM, "enum", "", CompletionItem.LOC_LOCAL))
	for class_name_str in _project_index.class_names():
		items.append(CompletionItem.new(class_name_str, CompletionItem.Kind.CLASS, "", "", CompletionItem.LOC_USER))
	for builtin in GdScriptLexicon.BUILTIN_TYPES:
		# Always rank StringName just above String (project convention: prefer StringName).
		var loc := CompletionItem.LOC_NATIVE - 1 if builtin == "StringName" else CompletionItem.LOC_NATIVE
		items.append(CompletionItem.new(builtin, CompletionItem.Kind.CLASS, "", "", loc))
	for engine_class in ClassDbIndex.all_classes():
		items.append(CompletionItem.new(engine_class, CompletionItem.Kind.CLASS))
	return items

# --- Type expression resolution ---------------------------------------------

## A type expression may be a plain type, a `Class.Enum`, or a current-doc enum.
func _resolve_type_expression(text: String, type_expr: String) -> String:
	if type_expr.contains("."):
		return type_expr
	if _is_current_enum(text, type_expr):
		return _qualify_current_enum(text, type_expr)
	return type_expr

# --- Member completion via chain resolution ---------------------------------

func _chain_completions(text: String, chain: String) -> Array[CompletionItem]:
	var segments := _split_chain(chain)
	if segments.is_empty():
		return []
	if segments.size() == 1 and segments[0] == "self":
		return _self_completions(text)
	var current_type := _resolve_head_type(text, segments[0])
	for i in range(1, segments.size()):
		if current_type.is_empty():
			return []
		current_type = _type_of_member(current_type, segments[i])
	if current_type.is_empty():
		return []
	# An external receiver (not the bare `self.` above): hide convention-private members.
	if hide_private_members:
		return _without_private(_all_members(current_type))
	return _all_members(current_type)

func _resolve_head_type(text: String, head: String) -> String:
	if head == "self":
		return _self_base(text)
	if ClassDB.class_exists(head) or BuiltinTypeMembers.has_type(head):
		return head
	if not _project_index.path_of(head).is_empty():
		return head
	if _is_current_enum(text, head):
		return _qualify_current_enum(text, head)
	var local_type := _local_symbol_type(text, head)
	if not local_type.is_empty():
		return local_type
	var inferred := DocumentScanner.var_type(text, head)
	if not inferred.is_empty():
		return inferred
	return _type_of_member(_self_base(text), head)

func _type_of_member(owner_type: String, member: String) -> String:
	for item in _all_members(owner_type):
		if item.text == member:
			return item.type_name
	return ""

func _local_symbol_type(text: String, name: String) -> String:
	for item in DocumentScanner.local_symbols(text):
		if item.text == name:
			return item.type_name
	return ""

# --- Member sets (recursive up the extends chain) ---------------------------

func _all_members(type_name: String) -> Array[CompletionItem]:
	var visited: Dictionary[String, bool] = {}
	return _collect_members(type_name, visited)

func _collect_members(type_name: String, visited: Dictionary[String, bool]) -> Array[CompletionItem]:
	if type_name.is_empty() or visited.has(type_name):
		return []
	visited[type_name] = true
	if type_name.contains("."):
		# A dotted type is either a native `enum` (int values) or an inner-class string-enum
		# (`Enums.Quality` → its `const X: StringName` members).
		var enum_items := _enum_value_items(type_name)
		return enum_items if not enum_items.is_empty() else _inner_strenum_members(type_name)
	if ClassDB.class_exists(type_name):
		return ClassDbIndex.members_of(type_name)
	if BuiltinTypeMembers.has_type(type_name):
		return BuiltinTypeMembers.members_of(type_name)
	var path := _project_index.path_of(type_name)
	if path.is_empty():
		return []
	var source := _source_text(path)
	var items := DocumentScanner.top_level_symbols(source)
	for item in items:
		# Inner enums/classes are reached as `Owner.Member` — qualify so the next hop resolves them.
		if item.kind == CompletionItem.Kind.ENUM or item.kind == CompletionItem.Kind.CLASS:
			item.type_name = type_name + "." + item.text
	var base := DocumentScanner.extends_base(source)
	if base.is_empty():
		base = _IMPLICIT_BASE
	items.append_array(_collect_members(base, visited))
	return items

## Values of a qualified enum "Class.Enum".
func _enum_value_items(qualified: String) -> Array[CompletionItem]:
	var parts := qualified.split(".")
	if parts.size() != 2:
		return []
	var path := _project_index.path_of(parts[0])
	if path.is_empty():
		return []
	var values: PackedStringArray = DocumentScanner.enum_values(_source_text(path)).get(parts[1], PackedStringArray())
	var items: Array[CompletionItem] = []
	for value in values:
		items.append(CompletionItem.new(value, CompletionItem.Kind.CONSTANT, "", "int", CompletionItem.LOC_LOCAL))
	return items

## Members of an inner-class string-enum ("Container.Inner") — its `const X: StringName` set.
func _inner_strenum_members(qualified: String) -> Array[CompletionItem]:
	var parts := qualified.split(".")
	if parts.size() != 2:
		return []
	var path := _project_index.path_of(parts[0])
	if path.is_empty():
		return []
	return DocumentScanner.inner_class_members(_source_text(path), parts[1])

func _self_completions(text: String) -> Array[CompletionItem]:
	var items := DocumentScanner.local_symbols(text)
	items.append_array(_all_members(_self_base(text)))
	return items

## Drops `_`-prefixed (convention-private) members — used for external receivers only.
func _without_private(items: Array[CompletionItem]) -> Array[CompletionItem]:
	var result: Array[CompletionItem] = []
	for item in items:
		if not item.text.begins_with("_"):
			result.append(item)
	return result

# --- Global completion ------------------------------------------------------

func _global_completions(text: String) -> Array[CompletionItem]:
	var items := DocumentScanner.local_symbols(text)
	items.append_array(_all_members(_self_base(text)))
	items.append_array(_static_global_pool())
	for class_name_str in _project_index.class_names():
		items.append(CompletionItem.new(class_name_str, CompletionItem.Kind.CLASS, "", "", CompletionItem.LOC_USER))
	return items

func _static_global_pool() -> Array[CompletionItem]:
	if not _static_pool.is_empty():
		return _static_pool
	for keyword in GdScriptLexicon.KEYWORDS:
		_static_pool.append(CompletionItem.new(keyword, CompletionItem.Kind.KEYWORD))
	for fn in GdScriptLexicon.GLOBAL_FUNCTIONS:
		_static_pool.append(CompletionItem.new(fn, CompletionItem.Kind.FUNCTION))
	for constant in GdScriptLexicon.GLOBAL_CONSTANTS:
		_static_pool.append(CompletionItem.new(constant, CompletionItem.Kind.CONSTANT))
	for engine_class in ClassDbIndex.all_classes():
		_static_pool.append(CompletionItem.new(engine_class, CompletionItem.Kind.CLASS))
	return _static_pool

# --- Enum helpers -----------------------------------------------------------

func _is_current_enum(text: String, name: String) -> bool:
	return DocumentScanner.enum_values(text).has(name)

## Qualifies a current-document enum to "ClassName.Enum" so it resolves via the
## project index (and live buffer). Falls back to "" when the doc has no class_name.
func _qualify_current_enum(text: String, enum_name: String) -> String:
	var declared := DocumentScanner.declared_class_name(text)
	return declared + "." + enum_name if not declared.is_empty() else ""

# --- Call-argument strenum binding --------------------------------------------

## The qualified strenum the argument at this caret should be (`Enums.Quality`), or "" when the
## caret isn't an argument bound to a strenum. Public so the argument validator lint can reuse it.
func expected_strenum_at(text: String, line: int, column: int) -> String:
	var ctx := _argument_context(_line_prefix(text, line, column))
	if ctx.is_empty():
		return ""
	var resolved := _resolve_call(text, ctx)
	var params: Array = resolved.get("params", [])
	var arg_index: int = ctx.get("arg_index", -1)
	if arg_index < 0 or arg_index >= params.size():
		return ""
	var param: Dictionary = params[arg_index]
	var ptype: String = param.get("type", "")
	if ptype != "" and ptype != "StringName":
		return ""
	var owner_source: String = resolved.get("source", "")
	var fn_name: String = ctx.get("func_name", "")
	var param_name: String = param.get("name", "")
	return _param_strenum(owner_source, fn_name, param_name)

## True when `qualified` names a known string-enum (top-level holder or inner-class holder).
func is_known_strenum(qualified: String) -> bool:
	return _is_known_strenum(qualified)

## The valid member leaf names of strenum `qualified` (its `const X: StringName` set).
func strenum_member_values(qualified: String) -> PackedStringArray:
	var out := PackedStringArray()
	for m in _all_members(qualified):
		if m.type_name == "StringName":
			out.append(m.text)
	return out

## The fully-qualified member names of an enum-like Dictionary key type — used to fill an enum-keyed
## Dictionary literal. Covers a native `enum` (`Class.Enum` → `Class.Enum.MEMBER`), an inner-class
## strenum (`Enums.Quality` → `Enums.Quality.Rare`), and a global strenum holder (`Direction` →
## `Direction.south`). Returns [] when `key_type` is not an enum-like type with resolvable members.
func enum_key_names(text: String, key_type: String) -> PackedStringArray:
	var out := PackedStringArray()
	# A dotted type (`GE.DMG`, `Enums.Quality`) resolves to ONLY its own enum/strenum members (no base
	# leak), so accept any int-enum CONSTANT or StringName const. A bare holder (`Direction`) resolves
	# up the `extends` chain too, so restrict to its StringName consts — that excludes inherited
	# Object/RefCounted int constants (`CONNECT_*`, `NOTIFICATION_*`) that aren't keys.
	var dotted := key_type.contains(".")
	for m in _all_members(key_type):
		var is_strenum_const := m.type_name == "StringName"
		var is_enum_value := dotted and m.kind == CompletionItem.Kind.CONSTANT
		if is_strenum_const or is_enum_value:
			out.append("%s.%s" % [key_type, m.text])
	return out

## If the caret sits in a call's argument list, returns {func_name, receiver, arg_index}; else {}.
## Scans left from the caret balancing brackets to the call's unmatched `(`; bails inside an
## array/dict literal (an unmatched `[`/`{` first).
func _argument_context(prefix_region: String) -> Dictionary:
	var depth := 0
	var arg_index := 0
	var open_pos := -1
	var i := prefix_region.length() - 1
	while i >= 0:
		var ch := prefix_region[i]
		if ch == ")" or ch == "]" or ch == "}":
			depth += 1
		elif ch == "(":
			if depth == 0:
				open_pos = i
				break
			depth -= 1
		elif ch == "[" or ch == "{":
			if depth == 0:
				return {}
			depth -= 1
		elif ch == "," and depth == 0:
			arg_index += 1
		i -= 1
	if open_pos < 0:
		return {}
	var before := prefix_region.substr(0, open_pos).rstrip(" \t")
	var fn_name := _trailing_identifier(before)
	if fn_name.is_empty():
		return {}
	var head := before.substr(0, before.length() - fn_name.length()).rstrip(" \t")
	var receiver := head.substr(0, head.length() - 1).strip_edges() if head.ends_with(".") else ""
	return {func_name = fn_name, receiver = receiver, arg_index = arg_index}

## Strenum option items (`Enums.Quality.Rare`) for the argument under the caret, or [] when the
## bound parameter isn't strenum-constrained.
func _argument_strenum_items(text: String, ctx: Dictionary) -> Array[CompletionItem]:
	if ctx.is_empty():
		return []
	var resolved := _resolve_call(text, ctx)
	var params: Array = resolved.get("params", [])
	var arg_index: int = ctx.get("arg_index", 0)
	if arg_index < 0 or arg_index >= params.size():
		return []
	var param: Dictionary = params[arg_index]
	var ptype: String = param.get("type", "")
	if ptype != "" and ptype != "StringName":
		return []  # a concretely-typed non-StringName parameter can't be a string-enum
	var owner_source: String = resolved.get("source", "")
	var fn_name: String = ctx.get("func_name", "")
	var param_name: String = param.get("name", "")
	var qualified := _param_strenum(owner_source, fn_name, param_name)
	if qualified.is_empty():
		return []
	var items: Array[CompletionItem] = []
	for m in _all_members(qualified):
		if m.type_name == "StringName":
			items.append(CompletionItem.new(qualified + "." + m.text, CompletionItem.Kind.ENUM, "strenum", "StringName", CompletionItem.LOC_LOCAL))
	return items

## Resolves a call's declared parameters and the source declaring it: {params, source}.
func _resolve_call(text: String, ctx: Dictionary) -> Dictionary:
	var fn_name: String = ctx.get("func_name", "")
	var receiver: String = ctx.get("receiver", "")
	if receiver.is_empty():
		var params := DocumentScanner.func_params(text, fn_name)
		if not params.is_empty():
			return {params = params, source = text}
		return _type_call(_self_base(text), fn_name)
	var rtype := _self_base(text) if receiver == "self" else _expression_type(text, receiver)
	return _type_call(rtype, fn_name) if not rtype.is_empty() else {params = [], source = ""}

## Walks `type_name` and its bases for the project source declaring `fn_name`; returns its params.
func _type_call(type_name: String, fn_name: String) -> Dictionary:
	var current := type_name
	var visited: Dictionary[String, bool] = {}
	while not current.is_empty() and not visited.has(current):
		visited[current] = true
		var path := _project_index.path_of(current)
		if path.is_empty():
			return {params = [], source = ""}  # engine type — no project source
		var source := _source_text(path)
		var params := DocumentScanner.func_params(source, fn_name)
		if not params.is_empty():
			return {params = params, source = source}
		current = DocumentScanner.extends_base(source)
		if current.is_empty():
			current = _IMPLICIT_BASE
	return {params = [], source = ""}

## The strenum a parameter binds to: an explicit `## @strenum` hint wins, else a name-match of the
## param to a known strenum's leaf name (case-insensitive). "" when unbound.
func _param_strenum(owner_source: String, fn_name: String, param_name: String) -> String:
	if not owner_source.is_empty():
		var hinted := DocumentScanner.strenum_hint(owner_source, fn_name, param_name)
		if not hinted.is_empty() and _is_known_strenum(hinted):
			return hinted
	return _strenum_by_leaf(param_name)

func _is_known_strenum(qualified: String) -> bool:
	return _project_index.is_inner_strenum(qualified) or _project_index.is_strenum(qualified)

## The known strenum whose leaf name equals `leaf` (case-insensitive), inner enums first, or "".
func _strenum_by_leaf(leaf: String) -> String:
	if leaf.is_empty():
		return ""
	var target := leaf.to_lower()
	for q in _project_index.inner_strenum_names():
		if _leaf_of(q).to_lower() == target:
			return q
	for q in _project_index.strenum_names():
		if q.to_lower() == target:
			return q
	return ""

func _leaf_of(qualified: String) -> String:
	var dot := qualified.rfind(".")
	return qualified.substr(dot + 1) if dot >= 0 else qualified

func _trailing_identifier(s: String) -> String:
	var start := s.length()
	while start > 0 and _is_ident_char(s[start - 1]):
		start -= 1
	return s.substr(start)

# --- Match-on-enum cases ------------------------------------------------------

## When the caret line sits inside a `match <subject>:` block and the subject resolves to an enum,
## returns the enum's values as fully-qualified case items (`Direction.NORTH`); [] otherwise.
func _match_case_completions(text: String, line: int, column: int) -> Array[CompletionItem]:
	var subject := _match_subject(text, line)
	if subject.is_empty():
		return []
	var enum_type := _expression_type(text, subject)
	return _enum_cases(text, enum_type) if not enum_type.is_empty() else []

## The line index of the `match …:` header at `caret_line` or directly enclosing it (-1 if none).
## Used by the "fill all cases" action so it works from the header or anywhere inside the block.
func match_header_line(text: String, caret_line: int) -> int:
	var lines := text.split("\n")
	if caret_line < 0 or caret_line >= lines.size():
		return -1
	if _re_match_header.search(lines[caret_line]) != null:
		return caret_line
	# Walk up, descending through intervening case/body indents (lowering the bar each time) until a
	# `match …:` is found at a smaller indent — or we run out (caret isn't inside a match block).
	var bar := _indent_of(lines[caret_line])
	for i in range(caret_line - 1, -1, -1):
		if lines[i].strip_edges().is_empty():
			continue
		var ind := _indent_of(lines[i])
		if ind < bar:
			if _re_match_header.search(lines[i]) != null:
				return i
			bar = ind
	return -1

## Fully-qualified enum case values for the `match …:` header at `header_line`, or [] when the
## subject isn't an enum (drives the fill-all-cases action).
func match_case_values(text: String, header_line: int) -> PackedStringArray:
	var lines := text.split("\n")
	if header_line < 0 or header_line >= lines.size():
		return PackedStringArray()
	var header := _re_match_header.search(lines[header_line])
	if header == null:
		return PackedStringArray()
	var enum_type := _expression_type(text, header.get_string(1).strip_edges())
	var out := PackedStringArray()
	if not enum_type.is_empty():
		for item in _enum_cases(text, enum_type):
			out.append(item.text)
	return out

## The subject of the `match` header that directly encloses `line` (the first line above it at a
## smaller indent must be that `match …:`), or "" when the caret isn't in a match case position.
func _match_subject(text: String, line: int) -> String:
	var lines := text.split("\n")
	if line <= 0 or line >= lines.size():
		return ""
	var caret_indent := _indent_of(lines[line])
	for i in range(line - 1, -1, -1):
		var above: String = lines[i]
		if above.strip_edges().is_empty():
			continue
		if _indent_of(above) < caret_indent:
			var header := _re_match_header.search(above)
			return header.get_string(1).strip_edges() if header != null else ""
	return ""

## Enum value items (`EnumName.VALUE` / `Class.Enum.VALUE`) for a resolved enum type, or [].
func _enum_cases(text: String, enum_type: String) -> Array[CompletionItem]:
	var values: PackedStringArray
	if enum_type.contains("."):
		var parts := enum_type.split(".")
		if parts.size() != 2 or _project_index.path_of(parts[0]).is_empty():
			return []
		values = DocumentScanner.enum_values(_source_text(_project_index.path_of(parts[0]))).get(parts[1], PackedStringArray())
	else:
		values = DocumentScanner.enum_values(text).get(enum_type, PackedStringArray())
	var items: Array[CompletionItem] = []
	for value in values:
		items.append(CompletionItem.new(enum_type + "." + value, CompletionItem.Kind.ENUM, "case", "", CompletionItem.LOC_LOCAL))
	return items

func _indent_of(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return n

# --- Helpers ----------------------------------------------------------------

func _self_base(text: String) -> String:
	var base := DocumentScanner.extends_base(text)
	return base if not base.is_empty() else _IMPLICIT_BASE

func _chain_expression(prefix_region: String) -> String:
	var m := _re_chain.search(prefix_region)
	return m.get_string(1) if m != null else ""

func _split_chain(expr: String) -> PackedStringArray:
	var names := PackedStringArray()
	var depth := 0
	var start := 0
	for i in expr.length():
		var ch := expr[i]
		if ch == "(" or ch == "[":
			depth += 1
		elif ch == ")" or ch == "]":
			depth -= 1
		elif ch == "." and depth == 0:
			names.append(_segment_name(expr.substr(start, i - start)))
			start = i + 1
	names.append(_segment_name(expr.substr(start)))
	return names

func _segment_name(segment: String) -> String:
	var m := _re_ident.search(segment.strip_edges())
	return m.get_string(0) if m != null else ""

func _line_prefix(text: String, line: int, column: int) -> String:
	var lines := text.split("\n")
	if line < 0 or line >= lines.size():
		return ""
	var line_text: String = lines[line]
	return line_text.substr(0, mini(column, line_text.length()))

func _dedup(items: Array[CompletionItem]) -> Array[CompletionItem]:
	var seen: Dictionary[String, bool] = {}
	var result: Array[CompletionItem] = []
	for item in items:
		if not seen.has(item.text):
			seen[item.text] = true
			result.append(item)
	return result

func _source_text(path: String) -> String:
	if _text_provider.is_valid():
		var provided: String = _text_provider.call(path)
		if not provided.is_empty():
			return provided
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text
