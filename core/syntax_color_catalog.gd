class_name SyntaxColorCatalog
## Single source of truth for the bulk syntax-colour targets shown in the editor's "Editor colours"
## submenu and named in the colour-picker prompt. Pure data: each target is (id, label, examples), kept
## as typed parallel arrays so callers never touch Variant. `label` is the short bucket word; `examples`
## are a few representative tokens so the user sees what a colour applies to without relying on the name.

## Target colour-store ids, in display order. Built in a function (not a const) because the per-type
## numeric ids come from SyntaxColorStore.type_id(), which is not a compile-time constant.
static func ids() -> Array[StringName]:
	var out: Array[StringName] = [
		SyntaxColorStore.CAT_KEYWORD,
		SyntaxColorStore.CAT_MEMBER,
		SyntaxColorStore.CAT_NUMBER,
		SyntaxColorStore.CAT_CONSTANT,
		SyntaxColorStore.CAT_STRING,
		SyntaxColorStore.CAT_STRING_NAME,
		SyntaxColorStore.CAT_FUNCTION,
		SyntaxColorStore.CAT_COMMENT,
		SyntaxColorStore.CAT_DOC_COMMENT,
		SyntaxColorStore.CAT_USER_CLASS,
		SyntaxColorStore.CAT_ENUM,
		SyntaxColorStore.CAT_BUILTIN_TYPE,
		SyntaxColorStore.CAT_NUMERIC,
		SyntaxColorStore.type_id("int"),
		SyntaxColorStore.type_id("float"),
		SyntaxColorStore.CAT_TRAIT,
		SyntaxColorStore.CAT_STRENUM,
	]
	return out

const _LABELS: PackedStringArray = [
	"Keywords", "Members", "Numbers", "Constants", "Strings", "StringNames", "Methods",
	"Comments", "Doc comments",
	"Classes", "Enums", "Built-in types", "Numerics", "int type", "float type", "Traits", "String enums",
]

const _EXAMPLES: PackedStringArray = [
	"if, for, var…", "position, name…", "123, 4.5", "MY_CONST, PI…",
	"\"hello\"", "&\"hello\"", "print, get_node…",
	"# note", "## docs",
	"MyClass, Player…", "MyEnum, State…", "String, Vector2…", "int, float",
	"int", "float", "Movable…", "Direction…",
]

static func labels() -> PackedStringArray:
	return _LABELS

static func examples() -> PackedStringArray:
	return _EXAMPLES

## "Label — examples" for a known target id (e.g. "Enums — MyEnum, State…"), else "".
static func describe(id: StringName) -> String:
	var index := ids().find(id)
	if index < 0:
		return ""
	return _LABELS[index] + " — " + _EXAMPLES[index]
