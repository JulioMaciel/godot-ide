extends "res://tests/framework/node_test_case.gd"
## e2e for DiagnosticsController — merges three diagnostic sources (compiler/lint/trait) per file,
## emits totals, and clears per-source. The compiler source is simulated by emitting the checker's
## `checked` signal directly (no subprocess); lint runs synchronously via lint_now.

const P := "res://x.gd"

var _ctrl: DiagnosticsController
var _checker: GdScriptChecker
var _last_errors := -1
var _last_warnings := -1


func before_test() -> void:
	super.before_test()
	_last_errors = -1
	_last_warnings = -1
	_checker = _mount(GdScriptChecker.new())
	_ctrl = _mount(DiagnosticsController.new())
	_ctrl.setup(_checker)


func _emit_compiler_error() -> void:
	var errs: Array[Diagnostic] = [Diagnostic.new(Diagnostic.Severity.ERROR, 0, "boom")]
	_checker.checked.emit(P, errs)  # -> _on_checked -> stores in the compiler source


func test_lint_now_produces_a_warning() -> void:
	_ctrl.lint_now(P, "var x = 1")  # untyped decl
	var d := _ctrl.diagnostics_for(P)
	assert_size(d, 1)
	assert_eq(d[0].severity, Diagnostic.Severity.WARNING)


func test_compiler_and_lint_merge_per_file() -> void:
	_emit_compiler_error()
	_ctrl.lint_now(P, "var x = 1")
	assert_size(_ctrl.diagnostics_for(P), 2)  # error + warning


func test_totals_changed_counts_errors_and_warnings() -> void:
	_ctrl.totals_changed.connect(func(e: int, w: int) -> void:
		_last_errors = e
		_last_warnings = w)
	_emit_compiler_error()
	assert_eq(_last_errors, 1)
	assert_eq(_last_warnings, 0)
	_ctrl.lint_now(P, "var x = 1")
	assert_eq(_last_warnings, 1)


func test_clear_compiler_leaves_lints() -> void:
	_emit_compiler_error()
	_ctrl.lint_now(P, "var x = 1")
	_ctrl.clear_compiler()
	var d := _ctrl.diagnostics_for(P)
	assert_size(d, 1)
	assert_eq(d[0].severity, Diagnostic.Severity.WARNING)


func test_request_lint_applies_after_debounce() -> void:
	_ctrl.request_lint(P, "var x = 1")
	assert_empty(_ctrl.diagnostics_for(P))  # debounced — nothing yet
	_ctrl._lint_timer.timeout.emit()        # simulate the debounce elapsing
	assert_size(_ctrl.diagnostics_for(P), 1)


func test_strenum_validator_surfaces_and_clears_via_controller() -> void:
	var engine := CompletionEngine.new()
	engine.set_project("res://proj")
	var quality := "class_name Quality\nconst Rare: StringName = &\"quality_rare\""
	var speed := "class_name Speed\nconst Fast: StringName = &\"speed_fast\""
	engine.refresh_file("res://proj/strenum/quality.gd", quality)
	engine.refresh_file("res://proj/strenum/speed.gd", speed)
	engine.set_text_provider(func(p: String) -> String:
		if p.ends_with("quality.gd"): return quality
		if p.ends_with("speed.gd"): return speed
		return "")
	_ctrl.set_strenum_engine(engine)
	# A wrong-enum argument is surfaced through the controller's merged diagnostics.
	_ctrl.lint_now(P, "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Speed.Fast)")
	var found := false
	for diag in _ctrl.diagnostics_for(P):
		if diag.severity == Diagnostic.Severity.WARNING and diag.message.contains("Quality"):
			found = true
	assert_true(found)
	# Re-linting a correct argument clears the strenum warning.
	_ctrl.lint_now(P, "func apply(quality: StringName) -> void:\n\tpass\nfunc use():\n\tapply(Quality.Rare)")
	for diag in _ctrl.diagnostics_for(P):
		assert_false(diag.message.contains("expects a"))
