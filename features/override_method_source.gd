class_name OverrideMethodSource
## Pure: turns a class's overridable (virtual) methods into ready-to-insert `func` stubs for the
## override-completion source. `virtuals` is the engine-introspected table from ClassDbIndex —
## each entry `{name, args:[{name,type}], return_type}` (return_type "" = void). `defined` lists the
## function names already declared in the document, so an already-overridden hook isn't offered again.
## Returns `[{name, insert_text}]`, where `insert_text` is the full typed stub (header + body line),
## body = `pass` for void / `return <default>` (via ReturnDefaults) for a typed return.

## Stub specs for every virtual not already defined, in the order `virtuals` arrives.
static func specs(virtuals: Array, defined: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in virtuals:
		var name: String = v.get("name", "")
		if name.is_empty() or name in defined:
			continue
		out.append({name = name, insert_text = _stub(v)})
	return out

## The full `func <name>(<params>) -> <ret>:\n\t<body>` text for one virtual descriptor.
static func _stub(v: Dictionary) -> String:
	var name: String = v.get("name", "")
	var params := PackedStringArray()
	var args: Array = v.get("args", [])
	for i in args.size():
		var arg: Dictionary = args[i]
		var arg_name: String = arg.get("name", "")
		if arg_name.is_empty():
			arg_name = "arg%d" % i
		var arg_type: String = arg.get("type", "")
		params.append("%s: %s" % [arg_name, arg_type] if not arg_type.is_empty() else arg_name)
	var ret_type: String = v.get("return_type", "")
	if ret_type.is_empty():
		ret_type = "void"
	var header := "func %s(%s) -> %s:" % [name, ", ".join(params), ret_type]
	var default := ReturnDefaults.value_for(ret_type)
	var body := "return " + default if not default.is_empty() else "pass"
	return header + "\n\t" + body
