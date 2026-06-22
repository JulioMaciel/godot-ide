class_name CompletionItemMapper
## Applies CompletionItems to a CodeEdit as completion options (kind icon + color).
## Single place that knows the CompletionItem.Kind -> CodeEdit.CodeCompletionKind map.

static func apply(edit: CodeEdit, items: Array[CompletionItem]) -> void:
	var highlighter := edit.syntax_highlighter as CodeHighlighter
	for item in items:
		var kind := _code_kind(item.kind)
		# Postfix options show a marker so the display is never exactly the typed id (CodeEdit hides an
		# option whose display equals the fully-typed word — a finished `expr.if` would otherwise vanish).
		var display := item.text + PostfixTemplate.DISPLAY_SUFFIX if item.detail == CompletionItem.DETAIL_POSTFIX else item.text
		edit.add_code_completion_option(kind, display, item.inserted_text(), _color(item, highlighter), null, null, item.location)

static func _code_kind(kind: int) -> int:
	match kind:
		CompletionItem.Kind.FUNCTION:
			return CodeEdit.KIND_FUNCTION
		CompletionItem.Kind.CLASS:
			return CodeEdit.KIND_CLASS
		CompletionItem.Kind.ENUM:
			return CodeEdit.KIND_ENUM
		CompletionItem.Kind.CONSTANT:
			return CodeEdit.KIND_CONSTANT
		CompletionItem.Kind.SIGNAL:
			return CodeEdit.KIND_SIGNAL
		CompletionItem.Kind.MEMBER, CompletionItem.Kind.VARIABLE:
			return CodeEdit.KIND_MEMBER
		_:
			return CodeEdit.KIND_PLAIN_TEXT

## Colours each option to MATCH the editor exactly. The authoritative source is the SAME live
## `CodeHighlighter` the editor uses: if it assigns this exact token a keyword colour — every named
## type, i.e. project classes, traits, strenum holders, built-in types, doc enums, language keywords
## — we copy that colour verbatim, so the popup can never drift from the code (and any user "Set
## colour" override is reflected for free, since the highlighter is built from SyntaxColors).
## Only kinds the highlighter colours by GLOBAL rule rather than per-keyword (methods, fields, locals)
## fall through to the matching global colour; anything the editor leaves uncoloured (engine ClassDB
## classes like `Node`/`AcceptDialog`) gets the editor's default text colour, exactly as in the code.
static func _color(item: CompletionItem, highlighter: CodeHighlighter) -> Color:
	if highlighter != null and highlighter.has_keyword_color(item.text):
		return highlighter.get_keyword_color(item.text)
	match item.kind:
		CompletionItem.Kind.FUNCTION:
			return SyntaxColors.function_color()      # CodeHighlighter.function_color
		CompletionItem.Kind.MEMBER, CompletionItem.Kind.VARIABLE:
			return SyntaxColors.member_color()        # CodeHighlighter.member_variable_color
		CompletionItem.Kind.CONSTANT:
			return SyntaxColors.number_color()        # consts share the number colour
		CompletionItem.Kind.KEYWORD:
			return SyntaxColors.keyword_color()
		_:
			return ThemeProvider.FG                   # engine class / uncoloured token = default text
