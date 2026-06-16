class_name CompletionController
extends RefCounted
## Bridges a CodeEditorView's completion request to the in-process CompletionEngine
## and feeds the results straight into the view's completion popup. Synchronous —
## no network/process round-trip, so the popup is always current.

var _engine: CompletionEngine

func _init(engine: CompletionEngine) -> void:
	_engine = engine

## Connected via `signal.connect(method.bind(view))`, so `view` is the last arg.
func on_completion_requested(_doc: EditorDocument, line: int, column: int, view: CodeEditorView) -> void:
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTOCOMPLETE_ENABLED, true):
		view.cancel_code_completion()
		return
	# Enum assignment (`var x: GE.DIRECTION =`): don't offer a type choice — insert
	# the qualified type path and let the user pick only the value.
	var enum_type := _engine.enum_assignment_type(view.text, line, column)
	if not enum_type.is_empty():
		DebugLog.line("[auto-enum] insert '%s.'" % enum_type)
		_insert_enum_path.call_deferred(view, enum_type)
		return
	var items := _engine.complete(view.text, line, column)
	DebugLog.line("[req] line=%d col=%d items=%d sample=[%s]" % [line, column, items.size(), _sample(items)])
	CompletionItemMapper.apply(view, items)
	view.update_code_completion_options(true)

func _insert_enum_path(view: CodeEditorView, enum_type: String) -> void:
	view.insert_text_at_caret(" " + enum_type + ".")
	view.request_code_completion(true)

func _sample(items: Array[CompletionItem]) -> String:
	var names := PackedStringArray()
	for i in mini(8, items.size()):
		names.append(items[i].text)
	return ", ".join(names)
