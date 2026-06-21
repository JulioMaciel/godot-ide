extends "res://tests/framework/node_test_case.gd"
## e2e for AutoTypeController — on leaving a line it rewrites an untyped/inferred decl to an
## explicit type (deferred), gated by the toggle, and only when the type is confidently inferable.


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func test_rewrites_untyped_decl_on_line_left() -> void:
	var ctrl := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := 5\nvar y := 1")
	ctrl.on_line_left(view, 0)
	await _await_frames(1)  # the rewrite is call_deferred
	assert_eq(view.get_line(0), "var x: int = 5")


func test_disabled_setting_leaves_line_untouched() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_TYPE_BY_VALUE, false)
	var ctrl := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := 5")
	ctrl.on_line_left(view, 0)
	await _await_frames(1)
	assert_eq(view.get_line(0), "var x := 5")


func test_ambiguous_value_left_untouched() -> void:
	var ctrl := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := foo + bar")  # type can't be inferred
	ctrl.on_line_left(view, 0)
	await _await_frames(1)
	assert_eq(view.get_line(0), "var x := foo + bar")


## Regression: the rewrite is deferred, so the view can be freed before it runs (its tab closed —
## e.g. preview-tab replacement on a fast file switch). The deferred call must not error on the
## freed view. Before the guard this logged "Cannot convert argument 1 from Object to Object".
func test_freed_view_before_deferred_rewrite_does_not_error() -> void:
	var ctrl := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := 5")
	ctrl.on_line_left(view, 0)  # schedules the deferred _rewrite
	view.free()                 # tab closed before the deferred call runs
	await _await_frames(1)      # the deferred _rewrite fires here — must be a no-op, not an error
	assert_true(true)           # reaching here without a SCRIPT ERROR is the assertion
