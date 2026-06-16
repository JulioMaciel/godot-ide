class_name AutoTypeController
extends RefCounted
## Auto type-by-value: when the caret leaves a line, rewrites an untyped/inferred
## `var`/`const` declaration to an explicit type inferred from its value, e.g.
## `var x := Vector2(1, 2)` -> `var x: Vector2 = Vector2(1, 2)`.
## Toggle: `editor/auto_type_by_value` (default on). Only rewrites when the type can be
## confidently inferred; ambiguous expressions are left untouched.

var _engine: CompletionEngine

func _init(engine: CompletionEngine) -> void:
	_engine = engine

func on_line_left(view: CodeEditorView, line_index: int) -> void:
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_TYPE_BY_VALUE, true):
		_rewrite.call_deferred(view, line_index)

func _rewrite(view: CodeEditorView, line_index: int) -> void:
	if line_index < 0 or line_index >= view.get_line_count():
		return
	var line_text := view.get_line(line_index)
	var rewritten := _engine.rewrite_untyped_declaration(view.text, line_text)
	if not rewritten.is_empty() and rewritten != line_text:
		DebugLog.line("[auto-type] %s" % rewritten.strip_edges())
		view.apply_explicit_type(line_index, rewritten)
