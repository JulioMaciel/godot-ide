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
# The signature line StringEnumExpander emits, used to recognise a generated string-enum holder.
static var _re_strenum_holder := RegEx.create_from_string("(?m)^\\s*const\\s+all\\s*:\\s*Array\\[StringName\\]\\s*=")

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
		var fm := _re_func.search(line)
		if fm != null:
			items.append(CompletionItem.new(fm.get_string(1), CompletionItem.Kind.FUNCTION, "", fm.get_string(2), CompletionItem.LOC_LOCAL))
			continue
		var vm := _re_var.search(line)
		if vm != null:
			items.append(CompletionItem.new(vm.get_string(1), CompletionItem.Kind.VARIABLE, "", vm.get_string(2), CompletionItem.LOC_LOCAL))
			continue
		var cm := _re_const.search(line)
		if cm != null:
			items.append(CompletionItem.new(cm.get_string(1), CompletionItem.Kind.CONSTANT, "", cm.get_string(2), CompletionItem.LOC_LOCAL))
			continue
		var em := _re_enum.search(line)
		if em != null:
			items.append(CompletionItem.new(em.get_string(1), CompletionItem.Kind.ENUM, "", "", CompletionItem.LOC_LOCAL))
			continue
		var sm := _re_signal.search(line)
		if sm != null:
			items.append(CompletionItem.new(sm.get_string(1), CompletionItem.Kind.SIGNAL, "", "", CompletionItem.LOC_LOCAL))
	return items

## The member name declared on a single line (func/var/const/enum/signal), or "" if the line
## declares no member. Used by collision detection to map a member to its exact line.
static func member_at_line(line: String) -> String:
	for re: RegEx in [_re_func, _re_var, _re_const, _re_enum, _re_signal]:
		var m := re.search(line)
		if m != null:
			return m.get_string(1)
	return ""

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
