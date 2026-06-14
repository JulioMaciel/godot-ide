class_name GdScriptHighlighterFactory
## Builds a dark-palette CodeHighlighter for GDScript. Beyond static keywords/types,
## it colors document-specific symbols that CodeHighlighter can't detect on its own
## (no `.` prefix): project class names + enum names (type color), enum values
## (member color), and consts (constant color) — given the document text.

const _KEYWORDS: PackedStringArray = [
	"if", "elif", "else", "for", "while", "match", "when", "break", "continue",
	"pass", "return", "class", "class_name", "extends", "is", "in", "as", "self",
	"signal", "func", "static", "const", "enum", "var", "breakpoint", "preload",
	"await", "yield", "assert", "super", "and", "or", "not", "namespace",
	"trait", "abstract",
]

const _TYPES: PackedStringArray = [
	"void", "int", "float", "bool", "String", "StringName", "NodePath", "Array",
	"Dictionary", "Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i",
	"Color", "Rect2", "Rect2i", "Transform2D", "Transform3D", "Basis", "Quaternion",
	"Plane", "AABB", "Callable", "Signal", "RID", "Object", "Variant",
	"PackedByteArray", "PackedInt32Array", "PackedInt64Array", "PackedFloat32Array",
	"PackedFloat64Array", "PackedStringArray", "PackedVector2Array",
	"PackedVector3Array", "PackedColorArray", "true", "false", "null",
]

static func create(doc_text: String = "", project_classes: PackedStringArray = PackedStringArray()) -> CodeHighlighter:
	var highlighter := CodeHighlighter.new()
	highlighter.number_color = ThemeProvider.NUMBER
	highlighter.symbol_color = ThemeProvider.SYMBOL
	highlighter.function_color = ThemeProvider.FUNCTION
	highlighter.member_variable_color = ThemeProvider.MEMBER
	for keyword in _KEYWORDS:
		highlighter.add_keyword_color(keyword, ThemeProvider.KEYWORD)
	for type_name in _TYPES:
		highlighter.add_keyword_color(type_name, ThemeProvider.TYPE)
	for class_name_str in project_classes:
		highlighter.add_keyword_color(class_name_str, ThemeProvider.TYPE)
	_color_document_symbols(highlighter, doc_text)
	# Color regions take precedence over keywords (strings/comments win).
	highlighter.add_color_region("\"", "\"", ThemeProvider.STRING)
	highlighter.add_color_region("'", "'", ThemeProvider.STRING)
	highlighter.add_color_region("#", "", ThemeProvider.COMMENT, true)
	return highlighter

static func _color_document_symbols(highlighter: CodeHighlighter, doc_text: String) -> void:
	if doc_text.is_empty():
		return
	var enums := DocumentScanner.enum_values(doc_text)
	for enum_name in enums:
		highlighter.add_keyword_color(enum_name, ThemeProvider.TYPE)
		for value in enums[enum_name]:
			highlighter.add_keyword_color(value, ThemeProvider.MEMBER)
	for item in DocumentScanner.local_symbols(doc_text):
		if item.kind == CompletionItem.Kind.CONSTANT:
			highlighter.add_keyword_color(item.text, ThemeProvider.NUMBER)
