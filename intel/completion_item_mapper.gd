class_name CompletionItemMapper
## Applies CompletionItems to a CodeEdit as completion options (kind icon + color).
## Single place that knows the CompletionItem.Kind -> CodeEdit.CodeCompletionKind map.

static func apply(edit: CodeEdit, items: Array[CompletionItem]) -> void:
	for item in items:
		var kind := _code_kind(item.kind)
		edit.add_code_completion_option(kind, item.text, item.inserted_text(), _color(item.kind), null, null, item.location)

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

static func _color(kind: int) -> Color:
	match kind:
		CompletionItem.Kind.FUNCTION:
			return ThemeProvider.FUNCTION
		CompletionItem.Kind.CLASS, CompletionItem.Kind.ENUM:
			return ThemeProvider.TYPE
		CompletionItem.Kind.CONSTANT:
			return ThemeProvider.NUMBER
		CompletionItem.Kind.MEMBER, CompletionItem.Kind.VARIABLE:
			return ThemeProvider.MEMBER
		CompletionItem.Kind.KEYWORD:
			return ThemeProvider.KEYWORD
		_:
			return ThemeProvider.FG
