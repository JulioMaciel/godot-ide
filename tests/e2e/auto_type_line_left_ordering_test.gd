extends "res://tests/framework/node_test_case.gd"
## e2e for the `line_left` signal ordering between `AutoTypeController` and shell-side diagnostics
## validation. `AutoTypeController.on_line_left` schedules its rewrite via `call_deferred` (view-
## lifetime safety — see DEVLOG), so a listener connected synchronously to the same `line_left`
## signal (mirroring `editor_shell.gd`'s `_on_view_line_left` -> `_validate_doc`) sees the PRE-rewrite
## text, not the "final" text a stale comment used to claim. `AutoTypeController.rewrite_applied`
## closes that gap by firing once the deferred rewrite actually lands, so a shell-side listener can
## re-validate against the real final text. This test builds a local mirror of `editor_shell.gd`'s
## exact wiring order (auto-type connected first, a validate-spy second, `rewrite_applied` spy).


var _validated_lines: Array[String] = []
var _rewrite_applied_docs: Array[EditorDocument] = []


func before_test() -> void:
	super.before_test()
	_validated_lines.clear()
	_rewrite_applied_docs.clear()


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func _spy_validate(view: CodeEditorView, _line_index: int) -> void:
	_validated_lines.append(view.get_line(0))


func _spy_rewrite_applied(doc: EditorDocument) -> void:
	_rewrite_applied_docs.append(doc)


func test_deferred_rewrite_lands_after_line_left_validate_and_signals_reapplication() -> void:
	var auto_type := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := 5\nvar y := 1")
	# Mirrors editor_shell.gd's connection order: auto-type first, then the validate listener.
	view.line_left.connect(auto_type.on_line_left)
	view.line_left.connect(_spy_validate)
	auto_type.rewrite_applied.connect(_spy_rewrite_applied)

	view.set_caret_line(0)
	view.set_caret_column(0)
	view.set_caret_line(1)  # real caret move; CodeEdit's caret_changed (and so line_left) fires next frame
	await _await_frames(2)  # one frame for caret_changed/line_left, one more for the deferred rewrite

	# _validated_lines was captured synchronously inside the line_left emission, strictly before
	# the deferred rewrite flushes — so it pins the real bug: validation sees the PRE-rewrite text.
	assert_eq(_validated_lines, ["var x := 5"])
	# By now (same frame's deferred-call flush) the rewrite has landed, and the new signal fired —
	# proving editor_shell can re-validate against the real final text instead of staying stale.
	assert_eq(view.get_line(0), "var x: int = 5")
	assert_eq(_rewrite_applied_docs.size(), 1)


func test_no_rewrite_applied_signal_when_value_is_ambiguous() -> void:
	var auto_type := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := foo + bar\nvar y := 1")
	view.line_left.connect(auto_type.on_line_left)
	auto_type.rewrite_applied.connect(_spy_rewrite_applied)

	view.set_caret_line(0)
	view.set_caret_line(1)
	await _await_frames(2)

	assert_eq(view.get_line(0), "var x := foo + bar")  # left untouched — type can't be inferred
	assert_empty(_rewrite_applied_docs)


func test_no_rewrite_applied_signal_when_setting_disabled() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_TYPE_BY_VALUE, false)
	var auto_type := AutoTypeController.new(CompletionEngine.new())
	var view := _make_view("var x := 5\nvar y := 1")
	view.line_left.connect(auto_type.on_line_left)
	auto_type.rewrite_applied.connect(_spy_rewrite_applied)

	view.set_caret_line(0)
	view.set_caret_line(1)
	await _await_frames(2)

	assert_eq(view.get_line(0), "var x := 5")  # disabled — left untouched
	assert_empty(_rewrite_applied_docs)
