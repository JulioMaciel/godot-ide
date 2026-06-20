extends "res://tests/framework/node_test_case.gd"
## e2e for ProjectDiagnosticsRunner — the on-demand project scan: an instant lint pass over every
## file, then a compile pass that advances one file at a time on the checker's `checked` signal,
## with progress + finished. Uses a no-op fake checker so the queue logic is deterministic (the real
## subprocess is covered by gdscript_checker_test).

## A checker that records requests instead of spawning the compiler; tests emit `checked` to advance.
class FakeChecker extends GdScriptChecker:
	var checked_paths: Array[String] = []
	func check(abs_path: String) -> void:
		checked_paths.append(abs_path)


const A := "res://a.gd"
const B := "res://b.gd"

var _files: Dictionary[String, String] = {}
var _checker: FakeChecker
var _diag: DiagnosticsController
var _runner: ProjectDiagnosticsRunner
var _finished := false
var _last_progress := Vector2i(-1, -1)


func before_test() -> void:
	super.before_test()
	_files = {A: "var x = 1", B: "var y: int = 2"}  # a.gd: untyped -> lint warning; b.gd: clean
	_finished = false
	_last_progress = Vector2i(-1, -1)
	_checker = _mount(FakeChecker.new())
	_diag = _mount(DiagnosticsController.new())
	_diag.setup(_checker)
	_runner = _mount(ProjectDiagnosticsRunner.new())
	_runner.setup(
		func() -> PackedStringArray: return PackedStringArray(_files.keys()),
		func(p: String) -> String: return _files.get(p, ""),
		_checker, _diag)
	_runner.finished.connect(func() -> void: _finished = true)
	_runner.progress.connect(func(done: int, total: int) -> void: _last_progress = Vector2i(done, total))


func test_lint_only_when_compiler_disabled() -> void:
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, false)
	_runner.start()
	assert_true(_finished)               # finishes immediately (no compile pass)
	assert_false(_runner.is_running())
	assert_size(_diag.diagnostics_for(A), 1)  # lint warning applied
	assert_empty(_diag.diagnostics_for(B))    # clean file


func test_full_scan_advances_through_queue_and_finishes() -> void:
	_runner.start()                      # lint all, then check the first file
	assert_true(_runner.is_running())
	assert_eq(_checker.checked_paths, [A])  # first file requested
	_checker.checked.emit(A, [] as Array[Diagnostic])  # advance
	assert_eq(_checker.checked_paths, [A, B])
	assert_eq(_last_progress, Vector2i(1, 2))
	_checker.checked.emit(B, [] as Array[Diagnostic])  # last file -> done
	assert_true(_finished)
	assert_false(_runner.is_running())
	assert_eq(_last_progress, Vector2i(2, 2))


func test_start_while_running_cancels() -> void:
	_runner.start()
	assert_true(_runner.is_running())
	_runner.start()  # toggle -> cancel
	assert_false(_runner.is_running())
	assert_true(_finished)
