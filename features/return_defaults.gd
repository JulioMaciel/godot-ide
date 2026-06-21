class_name ReturnDefaults
## Pure: the default return value (as source text) for a return type — used to seed a `return …`
## line when a function gains a non-void return type. `void` maps to "" (a sentinel: no return is
## inserted). Known builtins get their idiomatic literal or zero-arg constructor; everything else
## (user/engine classes — object types) defaults to `null`. Enums/strenums are handled by the
## caller (ReturnTypeCatalog), which knows their members.

# Types whose default isn't simply `Type()`.
const _LITERALS := {
	"void": "",
	"int": "0",
	"float": "0.0",
	"bool": "false",
	"String": "\"\"",
	"StringName": "&\"\"",
	"NodePath": "^\"\"",
	"Variant": "null",
	"Array": "[]",
	"Dictionary": "{}",
}

## The default-value source text for `type_name`. "" means "no return needed" (void). Object types
## and anything unrecognised default to `null`; remaining builtins (Vector*, Color, Packed*, …) use
## their zero-arg constructor `Type()`.
static func value_for(type_name: String) -> String:
	if _LITERALS.has(type_name):
		return _LITERALS[type_name]
	if type_name in GdScriptLexicon.BUILTIN_TYPES:
		return type_name + "()"
	return "null"
