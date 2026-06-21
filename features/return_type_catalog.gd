class_name ReturnTypeCatalog
## Pure: turns a return-type *layout* (ReturnTypeLayout) + the live dynamic data into the tree the
## picker renders. Each top-level element is either a **leaf option** {label, type, default, kind} —
## `label` shown, `type` written after `->`, `default` seeds the `return`, `kind` drives the swatch
## colour — or a **group** {group, items: [leaf options]} rendered as a submenu. Category placeholders
## ("@enums"/"@classes"/"@strenums") expand to their live options; `Variant` is never offered (the
## feature forces concrete types). Takes plain data (not the engine) so it unit-tests without a project.

## The syntax-colour bucket of an option (void counts as BUILTIN — the editor colours it as a type).
enum Kind { BUILTIN, ENUM, CLASS, STRENUM }

## Builds the picker tree for `layout`. `enum_members` maps current-file enum name → its members (the
## shape of DocumentScanner.enum_values); `top_strenums` are global strenum holders, `inner_strenums`
## qualified inner ones. De-dup is whole-tree; empty groups / empty placeholder expansions are dropped.
static func build(layout: Array, enum_members: Dictionary, project_classes: PackedStringArray,
		top_strenums: PackedStringArray, inner_strenums: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	for entry: Variant in layout:
		if entry is String:
			out.append_array(_expand(entry, seen, enum_members, project_classes, top_strenums, inner_strenums))
		elif entry is Dictionary:
			var items: Array[Dictionary] = []
			for token: String in ReturnTypeLayout.group_items(entry):
				items.append_array(_expand(token, seen, enum_members, project_classes, top_strenums, inner_strenums))
			if not items.is_empty():
				out.append({group = ReturnTypeLayout.group_name(entry), items = items})
	return out

## Backwards-compatible flat list (the default layout) — kept for callers/tests that don't supply a
## custom layout.
static func options(enum_members: Dictionary, project_classes: PackedStringArray,
		top_strenums: PackedStringArray, inner_strenums: PackedStringArray) -> Array[Dictionary]:
	return build(ReturnTypeLayout.default_layout(), enum_members, project_classes, top_strenums, inner_strenums)

## The leaf option(s) a single layout token contributes (a placeholder fans out; a static type is one).
static func _expand(token: String, seen: Dictionary, enum_members: Dictionary,
		project_classes: PackedStringArray, top_strenums: PackedStringArray,
		inner_strenums: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match token:
		ReturnTypeLayout.PH_ENUMS:
			for enum_name: String in enum_members:
				var members: PackedStringArray = enum_members[enum_name]
				_push(out, seen, enum_name, enum_name, _enum_default(enum_name, members), Kind.ENUM)
		ReturnTypeLayout.PH_CLASSES:
			for cls in project_classes:
				if not (cls in top_strenums):  # strenum holders belong under @strenums
					_push(out, seen, cls, cls, "null", Kind.CLASS)
		ReturnTypeLayout.PH_STRENUMS:
			for strenum in top_strenums:
				_push(out, seen, strenum, "StringName", ReturnDefaults.value_for("StringName"), Kind.STRENUM)
			for strenum in inner_strenums:
				_push(out, seen, strenum, "StringName", ReturnDefaults.value_for("StringName"), Kind.STRENUM)
		_:
			if token == "void" or token in GdScriptLexicon.BUILTIN_TYPES:
				_push(out, seen, token, token, ReturnDefaults.value_for(token), Kind.BUILTIN)
	return out

## An enum's default return: its first member (`Enum.MEMBER`, the readable choice) or `0` when the
## member list is unknown (every enum value is an int, so `0` is always assignable).
static func _enum_default(enum_name: String, members: PackedStringArray) -> String:
	if members.is_empty():
		return "0"
	return enum_name + "." + members[0]

static func _push(out: Array[Dictionary], seen: Dictionary, label: String, type: String, default: String, kind: Kind) -> void:
	if seen.has(label):
		return
	seen[label] = true
	out.append({label = label, type = type, default = default, kind = kind})
