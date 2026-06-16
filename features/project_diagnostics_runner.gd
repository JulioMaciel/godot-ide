class_name ProjectDiagnosticsRunner
extends Node
## On-demand project-wide scan: fills the diagnostics store from every project .gd file. The lint
## pass is instant (in-process, live buffers); the compile pass runs `--check-only` per file through
## the shared single-file checker, advancing one file at a time on its `checked` signal. Emits
## progress for the status bar and `finished` at the end. Re-issuing `start()` while a scan runs
## cancels it. Decoupled: the shell injects the file list, the text reader, the checker and the store.

signal progress(done: int, total: int)
signal finished()

var _files := Callable()        # () -> PackedStringArray
var _read := Callable()         # (path) -> String  (live buffer or disk)
var _checker: GdScriptChecker
var _diagnostics: DiagnosticsController

var _queue: PackedStringArray = PackedStringArray()
var _total: int = 0
var _running: bool = false

func setup(files_getter: Callable, read_file: Callable, checker: GdScriptChecker,
		diagnostics: DiagnosticsController) -> void:
	_files = files_getter
	_read = read_file
	_checker = checker
	_diagnostics = diagnostics
	_checker.checked.connect(_on_checked)

func is_running() -> bool:
	return _running

## Starts a scan, or cancels one already in flight (toggle on the shortcut).
func start() -> void:
	if _running:
		cancel()
		return
	var paths := _project_files()
	if paths.is_empty():
		return
	_lint_all(paths)  # instant warnings appear first
	# The compile pass is the slow half; skip it (lint-only) when compiler checks are disabled —
	# otherwise the queue would stall waiting for `checked` from a gated-off checker.
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, true):
		finished.emit()
		return
	_queue = paths.duplicate()
	_total = _queue.size()
	_running = true
	progress.emit(0, _total)
	_next()

func cancel() -> void:
	_queue = PackedStringArray()
	_running = false
	finished.emit()

# --- Internals --------------------------------------------------------------

func _lint_all(paths: PackedStringArray) -> void:
	for path in paths:
		_diagnostics.lint_now(path, _text_of(path))

func _next() -> void:
	if _queue.is_empty():
		_running = false
		finished.emit()
		return
	var path := _queue[0]
	_queue.remove_at(0)
	_checker.check(path)  # result stored by DiagnosticsController; we advance on `checked`

func _on_checked(_path: String, _diags: Array[Diagnostic]) -> void:
	if not _running:
		return
	progress.emit(_total - _queue.size(), _total)
	_next()

func _project_files() -> PackedStringArray:
	var v: Variant = _files.call()
	return v if v is PackedStringArray else PackedStringArray()

func _text_of(path: String) -> String:
	var v: Variant = _read.call(path)
	return v if v is String else ""
