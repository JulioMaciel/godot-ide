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

var _project_index := ProjectClassIndex.new()
var _static_pool: Array[CompletionItem] = []
var _text_provider := Callable()

func set_text_provider(provider: Callable) -> void:
	_text_provider = provider

func set_project(root_dir: String) -> void:
	_project_index.build(root_dir)

func refresh_file(path: String, text: String) -> void:
	_project_index.update_file(path, text)

func project_class_names() -> PackedStringArray:
	return _project_index.class_names()

func complete(text: String, line: int, column: int) -> Array[CompletionItem]:
	var prefix_region := _line_prefix(text, line, column)
	var items: Array[CompletionItem]
	if _is_type_position(prefix_region):
		items = _type_completions()
	else:
		var chain := _chain_expression(prefix_region)
		if chain.is_empty():
			items = _global_completions(text)
		else:
			items = _chain_completions(text, chain)
	return _dedup(items)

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

# --- Type-hint completion (after `:` / `->`, only types are valid) -----------

func _is_type_position(prefix_region: String) -> bool:
	return _re_type_decl.search(prefix_region) != null \
		or _re_type_param.search(prefix_region) != null \
		or _re_type_return.search(prefix_region) != null

func _type_completions() -> Array[CompletionItem]:
	var items: Array[CompletionItem] = []
	for class_name_str in _project_index.class_names():
		items.append(CompletionItem.new(class_name_str, CompletionItem.Kind.CLASS, "", "", CompletionItem.LOC_USER))
	for builtin in GdScriptLexicon.BUILTIN_TYPES:
		items.append(CompletionItem.new(builtin, CompletionItem.Kind.CLASS, "", "", CompletionItem.LOC_NATIVE))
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
		return _enum_value_items(type_name)
	if ClassDB.class_exists(type_name):
		return ClassDbIndex.members_of(type_name)
	if BuiltinTypeMembers.has_type(type_name):
		return BuiltinTypeMembers.members_of(type_name)
	var path := _project_index.path_of(type_name)
	if path.is_empty():
		return []
	var source := _source_text(path)
	var items := DocumentScanner.local_symbols(source)
	for item in items:
		if item.kind == CompletionItem.Kind.ENUM:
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

func _self_completions(text: String) -> Array[CompletionItem]:
	var items := DocumentScanner.local_symbols(text)
	items.append_array(_all_members(_self_base(text)))
	return items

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
