class_name AutoTypeController
extends RefCounted
## Auto type-by-value: when the caret leaves a line, normalizes a plain untyped
## `var`/`const NAME = RHS` declaration to Godot's `:=` inference form, e.g.
## `var x = Vector2(1, 2)` -> `var x := Vector2(1, 2)`. A line already written as
## `:=` is left as-is.
## Toggle: `editor/auto_type_by_value` (default on). Only rewrites when the type can be
## confidently inferred; ambiguous expressions are left untouched.

## Fires once the deferred rewrite actually lands, so callers can re-validate against the final
## (possibly auto-typed) text — `apply_explicit_type` suppresses `text_edited` for this rewrite.
signal rewrite_applied(doc: EditorDocument)

var _engine: CompletionEngine

func _init(engine: CompletionEngine) -> void:
	_engine = engine

func on_line_left(view: CodeEditorView, line_index: int) -> void:
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_TYPE_BY_VALUE, true):
		# Defer by instance id, not the object itself: the view can be freed before this runs (its tab
		# closed in the meantime — e.g. preview-tab replacement on a fast file switch). Passing a freed
		# Object to a typed deferred parameter fails the call's argument conversion *before* the body
		# runs ("Cannot convert argument 1 from Object to Object"), so an in-body validity check can't
		# catch it; an int id resolved via `instance_from_id` (null when gone) can.
		_rewrite.call_deferred(view.get_instance_id(), line_index)

func _rewrite(view_id: int, line_index: int) -> void:
	var view := instance_from_id(view_id) as CodeEditorView
	if view == null:
		return  # the view was freed (its tab closed) between scheduling and now
	if line_index < 0 or line_index >= view.get_line_count():
		return
	var line_text := view.get_line(line_index)
	var rewritten := _engine.rewrite_untyped_declaration(view.text, line_text)
	if not rewritten.is_empty() and rewritten != line_text:
		DebugLog.line("[auto-type] %s" % rewritten.strip_edges())
		view.apply_explicit_type(line_index, rewritten)
		if view.document != null:
			rewrite_applied.emit(view.document)
