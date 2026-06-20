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

static func create(doc_text: String = "", project_classes: PackedStringArray = PackedStringArray(), trait_names: PackedStringArray = PackedStringArray(), strenum_names: PackedStringArray = PackedStringArray()) -> CodeHighlighter:
	var highlighter := CodeHighlighter.new()
	# Global colours go through SyntaxColors so per-category overrides (cat:keyword/member/number/…)
	# apply; with no override each resolves to its ThemeProvider default.
	highlighter.number_color = SyntaxColors.number_color()
	highlighter.symbol_color = ThemeProvider.SYMBOL
	highlighter.function_color = SyntaxColors.function_color()
	highlighter.member_variable_color = SyntaxColors.member_color()
	var keyword_color := SyntaxColors.keyword_color()
	for keyword in _KEYWORDS:
		highlighter.add_keyword_color(keyword, keyword_color)
	# Type/class/trait/strenum colours: per-name → category → default (strenum holders are added last
	# so their colour wins over the generic user-class colour).
	for type_name in _TYPES:
		highlighter.add_keyword_color(type_name, SyntaxColors.type_color(type_name))
	for class_name_str in project_classes:
		highlighter.add_keyword_color(class_name_str, SyntaxColors.user_class_color(class_name_str))
	for trait_name in trait_names:
		highlighter.add_keyword_color(trait_name, SyntaxColors.trait_color(trait_name))
	for strenum_name in strenum_names:
		highlighter.add_keyword_color(strenum_name, SyntaxColors.strenum_color(strenum_name))
	_color_document_symbols(highlighter, doc_text)
	# Color regions take precedence over keywords (strings/comments win).
	# StringName literals (&"...") have their own start key so the `&` is included in the
	# string-colored span — it only matches when immediately followed by a quote, so a bare
	# `&` (bitwise-and) still falls through to symbol_color. StringName literals get their own
	# colour, distinct from plain String literals.
	var string_color := SyntaxColors.string_color()
	var string_name_color := SyntaxColors.string_name_color()
	highlighter.add_color_region("&\"", "\"", string_name_color)
	highlighter.add_color_region("&'", "'", string_name_color)
	highlighter.add_color_region("\"", "\"", string_color)
	highlighter.add_color_region("'", "'", string_color)
	# Documentation comments (`##`) get their own colour, distinct from plain `#` comments.
	# CodeHighlighter sorts regions by start-key length descending, so `##` is matched before
	# `#` regardless of add order — a `##` line never falls through to the plain-comment colour.
	highlighter.add_color_region("##", "", SyntaxColors.doc_comment_color(), true)
	highlighter.add_color_region("#", "", SyntaxColors.comment_color(), true)
	return highlighter

static func _color_document_symbols(highlighter: CodeHighlighter, doc_text: String) -> void:
	if doc_text.is_empty():
		return
	var member_color := SyntaxColors.member_color()
	var constant_color := SyntaxColors.constant_color()
	var enums := DocumentScanner.enum_values(doc_text)
	for enum_name in enums:
		highlighter.add_keyword_color(enum_name, SyntaxColors.enum_color(enum_name))
		for value in enums[enum_name]:
			highlighter.add_keyword_color(value, member_color)
	for item in DocumentScanner.local_symbols(doc_text):
		if item.kind == CompletionItem.Kind.CONSTANT:
			highlighter.add_keyword_color(item.text, constant_color)
