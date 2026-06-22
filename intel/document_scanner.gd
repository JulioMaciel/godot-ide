class_name DocumentScanner
## Lightweight, regex-based scanner for a single GDScript document. Extracts the
## symbols a full parser would, good enough for context-aware completion without
## compiling the script (which would need the whole project's dependency graph).

static var _re_extends := RegEx.create_from_string("^\\s*extends\\s+\"?([A-Za-z_][A-Za-z0-9_]*)")
static var _re_class_name := RegEx.create_from_string("^\\s*class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
# Type captures allow a dotted type (`GE.DIRECTION`, `Foo.Inner`); `[\w.]*` stops at `[` so a
# typed collection still captures the outer type (`Array[int]` → `Array`).
static var _re_func := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+([A-Za-z_]\\w*)\\s*\\(.*\\)\\s*(?:->\\s*([A-Za-z_][\\w.]*))?")
static var _re_var := RegEx.create_from_string("^\\s*(?:@\\w+\\s+)*(?:static\\s+)?var\\s+([A-Za-z_]\\w*)(?:\\s*:\\s*([A-Za-z_][\\w.]*))?")
static var _re_const := RegEx.create_from_string("^\\s*const\\s+([A-Za-z_]\\w*)(?:\\s*:\\s*([A-Za-z_][\\w.]*))?")
static var _re_enum := RegEx.create_from_string("^\\s*enum\\s+([A-Za-z_]\\w*)")
static var _re_signal := RegEx.create_from_string("^\\s*signal\\s+([A-Za-z_]\\w*)")
static var _re_enum_block := RegEx.create_from_string("(?s)enum\\s+([A-Za-z_]\\w*)\\s*\\{([^}]*)\\}")
static var _re_leading_ident := RegEx.create_from_string("^[A-Za-z_]\\w*")
# The signature line StringEnumExpander emits, used to recognise a generated (top-level) string-enum
# holder. Anchored at column 0 so an indented inner-class `const all` (the Enums.Quality form) is not
# mistaken for a top-level holder.
static var _re_strenum_holder := RegEx.create_from_string("(?m)^const\\s+all\\s*:\\s*Array\\[StringName\\]\\s*=")
# An inner class declaration (`class Quality:`); its members live in the indented block below.
static var _re_inner_class := RegEx.create_from_string("^\\s*class\\s+([A-Za-z_]\\w*)\\s*:")
# A `const X: StringName` line — marks an inner class as a string-enum (the Enums.Quality.Rare form).
static var _re_strenum_const := RegEx.create_from_string("^\\s*const\\s+[A-Za-z_]\\w*\\s*:\\s*StringName\\b")
# A single parameter `name: Type` / `name := default` / `name` — captures the name and (optional) type.
static var _re_param := RegEx.create_from_string("^([A-Za-z_]\\w*)\\s*(?::\\s*([A-Za-z_][\\w.]*))?")
# A `## @strenum param: Enums.Quality` binding hint (param "->" denotes the return value).
static var _re_strenum_hint := RegEx.create_from_string("@strenum\\s+(->|[A-Za-z_]\\w*)\\s*:?\\s*([A-Za-z_][\\w.]*)")

static func extends_base(text: String) -> String:
	for line in text.split("\n"):
		var m := _re_extends.search(line)
		if m != null:
			return m.get_string(1)
	return ""

## True when the document is a generated string-enum holder (a `class_name` with the
## `const all: Array[StringName] = …` line StringEnumExpander produces).
static func is_string_enum_holder(text: String) -> bool:
	return not declared_class_name(text).is_empty() and _re_strenum_holder.search(text) != null

static func declared_class_name(text: String) -> String:
	for line in text.split("\n"):
		var m := _re_class_name.search(line)
		if m != null:
			return m.get_string(1)
	return ""

## File-scope (and visible local) symbols declared in the document.
static func local_symbols(text: String) -> Array[CompletionItem]:
	var items: Array[CompletionItem] = []
	for line in text.split("\n"):
		var sym := _line_symbol(line)
		if sym != null:
			items.append(sym)
	return items

## Top-level (column-0) declarations only — the direct members of a class. Excludes function-body
## locals and inner-class members (those are reached via `Outer.Inner`), so external member completion
## of a class lists just its own members plus its inner classes/enums.
static func top_level_symbols(text: String) -> Array[CompletionItem]:
	var items: Array[CompletionItem] = []
	for line in text.split("\n"):
		if not line.is_empty() and (line[0] == "\t" or line[0] == " "):
			continue
		var sym := _line_symbol(line)
		if sym != null:
			items.append(sym)
	return items

## The single symbol declared on `line` (inner class / func / var / const / enum / signal), or null.
static func _line_symbol(line: String) -> CompletionItem:
	var clsm := _re_inner_class.search(line)
	if clsm != null:
		return CompletionItem.new(clsm.get_string(1), CompletionItem.Kind.CLASS, "", "", CompletionItem.LOC_LOCAL)
	var fm := _re_func.search(line)
	if fm != null:
		return CompletionItem.new(fm.get_string(1), CompletionItem.Kind.FUNCTION, "", fm.get_string(2), CompletionItem.LOC_LOCAL)
	var vm := _re_var.search(line)
	if vm != null:
		return CompletionItem.new(vm.get_string(1), CompletionItem.Kind.VARIABLE, "", vm.get_string(2), CompletionItem.LOC_LOCAL)
	var cm := _re_const.search(line)
	if cm != null:
		return CompletionItem.new(cm.get_string(1), CompletionItem.Kind.CONSTANT, "", cm.get_string(2), CompletionItem.LOC_LOCAL)
	var em := _re_enum.search(line)
	if em != null:
		return CompletionItem.new(em.get_string(1), CompletionItem.Kind.ENUM, "", "", CompletionItem.LOC_LOCAL)
	var sm := _re_signal.search(line)
	if sm != null:
		return CompletionItem.new(sm.get_string(1), CompletionItem.Kind.SIGNAL, "", "", CompletionItem.LOC_LOCAL)
	return null

## Names of inner classes (`class Foo:`) declared in the document.
static func inner_classes(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	for line in text.split("\n"):
		var m := _re_inner_class.search(line)
		if m != null:
			result.append(m.get_string(1))
	return result

## Inner classes that are string-enum holders (declare at least one `const X: StringName`).
static func inner_strenum_classes(text: String) -> PackedStringArray:
	var result := PackedStringArray()
	for name_str in inner_classes(text):
		if _re_strenum_const.search(inner_class_body(text, name_str)) != null:
			result.append(name_str)
	return result

## The indented body of inner class `name` (lines below `class name:` indented past it), or "".
static func inner_class_body(text: String, name: String) -> String:
	var header := RegEx.create_from_string("^(\\s*)class\\s+" + name + "\\s*:")
	var class_indent := -1
	var body := PackedStringArray()
	for line in text.split("\n"):
		if class_indent == -1:
			var hm := header.search(line)
			if hm != null:
				class_indent = hm.get_string(1).length()
			continue
		if line.strip_edges().is_empty() or _indent_len(line) > class_indent:
			body.append(line)
		else:
			break
	return "\n".join(body)

## Members declared inside inner class `name` (its consts/vars/funcs/…), or [].
static func inner_class_members(text: String, name: String) -> Array[CompletionItem]:
	return local_symbols(inner_class_body(text, name))

## Absolute line index of `member`'s declaration inside inner class `inner_name`, or -1. Scoped to
## the inner class body, so a member name reused in another inner class resolves to the right one.
static func inner_member_line(text: String, inner_name: String, member: String) -> int:
	var header := RegEx.create_from_string("^(\\s*)class\\s+" + inner_name + "\\s*:")
	var decl := RegEx.create_from_string("^\\s*(?:@\\w+(?:\\([^)]*\\))?\\s+)*(?:static\\s+)?(?:var|const|func|signal|enum)\\s+" + member + "\\b")
	var class_indent := -1
	var lines := text.split("\n")
	for i in lines.size():
		var line: String = lines[i]
		if class_indent == -1:
			var hm := header.search(line)
			if hm != null:
				class_indent = hm.get_string(1).length()
			continue
		if line.strip_edges().is_empty():
			continue
		if _indent_len(line) <= class_indent:
			break  # left the inner class body
		if decl.search(line) != null:
			return i
	return -1

static func _indent_len(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return n

## The member name declared on a single line (func/var/const/enum/signal), or "" if the line
## declares no member. Used by collision detection to map a member to its exact line.
static func member_at_line(line: String) -> String:
	for re: RegEx in [_re_func, _re_var, _re_const, _re_enum, _re_signal]:
		var m := re.search(line)
		if m != null:
			return m.get_string(1)
	return ""

## The member declared on a single line as `{kind, name}` (kind ∈ class/function/variable/constant/
## enum/signal), or `{}` if the line declares no member. Unlike `member_at_line` this also recognises
## an inner `class X:` header and reports the declaration *kind*, for duplicate-member diagnostics.
static func member_decl_at_line(line: String) -> Dictionary:
	var clsm := _re_inner_class.search(line)
	if clsm != null:
		return {kind = "class", name = clsm.get_string(1)}
	var fm := _re_func.search(line)
	if fm != null:
		return {kind = "function", name = fm.get_string(1)}
	var vm := _re_var.search(line)
	if vm != null:
		return {kind = "variable", name = vm.get_string(1)}
	var cm := _re_const.search(line)
	if cm != null:
		return {kind = "constant", name = cm.get_string(1)}
	var em := _re_enum.search(line)
	if em != null:
		return {kind = "enum", name = em.get_string(1)}
	var sm := _re_signal.search(line)
	if sm != null:
		return {kind = "signal", name = sm.get_string(1)}
	return {}

## Maps each enum name in the document to its value identifiers (comment-stripped).
static func enum_values(text: String) -> Dictionary[String, PackedStringArray]:
	var result: Dictionary[String, PackedStringArray] = {}
	for block in _re_enum_block.search_all(text):
		var enum_name := block.get_string(1)
		var values := PackedStringArray()
		for entry in _strip_comments(block.get_string(2)).split(","):
			var km := _re_leading_ident.search(entry.strip_edges())
			if km != null:
				values.append(km.get_string(0))
		result[enum_name] = values
	return result

static func _strip_comments(body: String) -> String:
	var cleaned := ""
	for line in body.split("\n"):
		var hash_pos := line.find("#")
		cleaned += (line if hash_pos == -1 else line.substr(0, hash_pos)) + "\n"
	return cleaned

## Best-effort type of a declared variable: `var x: Type` or `var x := Type(...)`
## / `var x := Type.new()`. Returns "" if not resolvable.
static func var_type(text: String, var_name: String) -> String:
	var re_typed := RegEx.create_from_string("^\\s*(?:@\\w+\\s+)*(?:static\\s+)?var\\s+" + var_name + "\\s*:\\s*([A-Za-z_][\\w.]*)")
	var re_infer := RegEx.create_from_string("^\\s*(?:@\\w+\\s+)*(?:static\\s+)?var\\s+" + var_name + "\\s*:?=\\s*([A-Za-z_]\\w*)\\s*[.(]")
	for line in text.split("\n"):
		var mt := re_typed.search(line)
		if mt != null:
			return mt.get_string(1)
		var mi := re_infer.search(line)
		if mi != null:
			return mi.get_string(1)
	return ""

## Ordered parameters of `func_name`: an Array of {name, type} ("" type when untyped). [] if not found.
static func func_params(text: String, func_name: String) -> Array[Dictionary]:
	var re := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+" + func_name + "\\s*\\((.*)\\)")
	for line in text.split("\n"):
		var m := re.search(line)
		if m != null:
			return _parse_params(m.get_string(1))
	return []

## True when the document declares `func func_name` (distinguishes "no such function" from a real
## function that happens to take no parameters — both give func_params == []).
static func has_func(text: String, func_name: String) -> bool:
	var re := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+" + func_name + "\\b")
	for line in text.split("\n"):
		if re.search(line) != null:
			return true
	return false

## The declared return type of `func_name` (`-> Type`), or "" when it's untyped or not found.
static func func_return_type(text: String, func_name: String) -> String:
	var re := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+" + func_name + "\\s*\\(.*\\)\\s*->\\s*([A-Za-z_][\\w.]*)")
	for line in text.split("\n"):
		var m := re.search(line)
		if m != null:
			return m.get_string(1)
	return ""

static func _parse_params(list: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for token in _split_top_level(list, ","):
		var pm := _re_param.search(token.strip_edges())
		if pm != null:
			result.append({name = pm.get_string(1), type = pm.get_string(2)})
	return result

## The strenum a `## @strenum <param>: <Enum>` hint above `func_name` binds `param_name` to, or "".
## Use param_name "->" for a return-value hint.
static func strenum_hint(text: String, func_name: String, param_name: String) -> String:
	var func_re := RegEx.create_from_string("^\\s*(?:static\\s+)?func\\s+" + func_name + "\\b")
	var lines := text.split("\n")
	var func_line := -1
	for i in lines.size():
		if func_re.search(lines[i]) != null:
			func_line = i
			break
	if func_line < 0:
		return ""
	var j := func_line - 1
	while j >= 0 and lines[j].strip_edges().begins_with("#"):
		var hm := _re_strenum_hint.search(lines[j])
		if hm != null and hm.get_string(1) == param_name:
			return hm.get_string(2)
		j -= 1
	return ""

## Splits `s` on the single char `sep`, ignoring separators nested inside () [] {} (so a typed
## collection or a constructor default with commas doesn't oversplit a parameter list).
static func _split_top_level(s: String, sep: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var depth := 0
	var start := 0
	for i in s.length():
		var ch := s[i]
		if ch == "(" or ch == "[" or ch == "{":
			depth += 1
		elif ch == ")" or ch == "]" or ch == "}":
			depth -= 1
		elif ch == sep and depth == 0:
			parts.append(s.substr(start, i - start))
			start = i + 1
	parts.append(s.substr(start))
	return parts
