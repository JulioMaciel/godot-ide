class_name ReturnTypeCatalog
## Pure: the curated, ordered return-type option list shown by the right-click return-type picker.
## Each option is {label, type, default, kind}: `label` is what the menu shows, `type` is the text
## written after `->`, `default` is the seed `return` value, `kind` tells the UI which syntax colour
## to swatch the entry with (mirroring the editor highlighting). Order: void → builtins → current-file
## enums → project classes → strenums. Strenums map to the `StringName` type (a strenum can't be a
## real type) but keep their own label/colour. `Variant` is intentionally excluded — the feature
## forces concrete types. Takes plain data (not the engine) so it unit-tests without a project.

## The syntax-colour bucket of an option (void counts as BUILTIN — the editor colours it as a type).
enum Kind { BUILTIN, ENUM, CLASS, STRENUM }

## Builds the option list. `enum_members` maps current-file enum name → its members (the shape of
## DocumentScanner.enum_values); `project_classes` excludes nothing (strenum holders are filtered out
## here); `top_strenums` are global strenum holders, `inner_strenums` are qualified inner ones.
static func options(enum_members: Dictionary, project_classes: PackedStringArray,
		top_strenums: PackedStringArray, inner_strenums: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	_add(out, seen, "void", "void", "", Kind.BUILTIN)
	for builtin in GdScriptLexicon.BUILTIN_TYPES:
		if builtin == "Variant":
			continue
		_add(out, seen, builtin, builtin, ReturnDefaults.value_for(builtin), Kind.BUILTIN)
	for enum_name: String in enum_members:
		var members: PackedStringArray = enum_members[enum_name]
		_add(out, seen, enum_name, enum_name, _enum_default(enum_name, members), Kind.ENUM)
	for cls in project_classes:
		if cls in top_strenums:
			continue  # a strenum holder — listed under strenums, not as a plain class
		_add(out, seen, cls, cls, "null", Kind.CLASS)
	for strenum in top_strenums:
		_add(out, seen, strenum, "StringName", ReturnDefaults.value_for("StringName"), Kind.STRENUM)
	for strenum in inner_strenums:
		_add(out, seen, strenum, "StringName", ReturnDefaults.value_for("StringName"), Kind.STRENUM)
	return out

## An enum's default return: its first member (`Enum.MEMBER`, the readable choice) or `0` when the
## member list is unknown (every enum value is an int, so `0` is always assignable).
static func _enum_default(enum_name: String, members: PackedStringArray) -> String:
	if members.is_empty():
		return "0"
	return enum_name + "." + members[0]

static func _add(out: Array[Dictionary], seen: Dictionary, label: String, type: String, default: String, kind: Kind) -> void:
	if seen.has(label):
		return
	seen[label] = true
	out.append({label = label, type = type, default = default, kind = kind})
