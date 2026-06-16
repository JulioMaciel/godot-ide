class_name GdScriptChecker
extends Node
## Runs the real GDScript compiler over one file via `--check-only` in a background Thread,
## captures its console output, and emits the parsed Diagnostics. A single worker runs at a
## time; a request arriving mid-check is coalesced (only the latest pending one re-runs).
## The file must be on disk (checks read disk), so the shell drives this after a save.

signal checked(file_path: String, diagnostics: Array[Diagnostic])

var _exe := Callable()      # () -> String  (path to a Godot binary that can --check-only)
var _root := Callable()     # () -> String  (edited project root; res:// maps here)

var _thread: Thread = null
var _running: bool = false
var _pending: String = ""

func setup(exe_getter: Callable, root_getter: Callable) -> void:
	_exe = exe_getter
	_root = root_getter

## Requests a check of `abs_path`. No-op for files outside the project root (can't be made
## into a res:// path). Coalesces while a check is in flight.
func check(abs_path: String) -> void:
	var root: String = _root.call()
	if root.is_empty() or not abs_path.begins_with(root):
		return
	if _running:
		_pending = abs_path
		return
	_start(abs_path)

func _start(abs_path: String) -> void:
	_running = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_thread = Thread.new()
	_thread.start(_run.bind(abs_path, _exe.call(), _root.call()))

# --- Worker thread ----------------------------------------------------------

func _run(abs_path: String, exe: String, root: String) -> void:
	var res_path := _to_res(abs_path, root)
	var args := PackedStringArray(["--headless", "--path", root, "--check-only", "--script", res_path])
	var output: Array = []
	OS.execute(exe, args, output, true)
	var text: String = output[0] if not output.is_empty() else ""
	_finish.call_deferred(abs_path, res_path, text)

# --- Back on the main thread ------------------------------------------------

func _finish(abs_path: String, res_path: String, text: String) -> void:
	_running = false
	var mine: Array[Diagnostic] = []
	for diag in DiagnosticParser.parse(text):
		if diag.res_path == res_path:  # only this file's own problems (ignore dependencies)
			diag.file_path = abs_path
			mine.append(diag)
	checked.emit(abs_path, mine)
	if not _pending.is_empty():
		var next := _pending
		_pending = ""
		_start(next)

func _to_res(abs_path: String, root: String) -> String:
	return "res://" + abs_path.substr(root.length()).trim_prefix("/")

func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
