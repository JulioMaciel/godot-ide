extends "res://tests/framework/node_test_case.gd"
## e2e for GdScriptChecker — runs the REAL GDScript compiler (--check-only) on a file in a
## background thread and emits parsed Diagnostics. Async: we await the `checked` signal.
## Uses the running Godot binary (OS.get_executable_path) against a minimal temp project.

const _ROOT_USER := "user://gdide_check_test"

var _got := false
var _captured_path := ""
var _captured: Array[Diagnostic] = []


func before_test() -> void:
	super.before_test()
	_got = false
	_captured_path = ""
	_captured = []
	_rmtree(_ROOT_USER)
	DirAccess.make_dir_recursive_absolute(_ROOT_USER)
	_write(_ROOT_USER + "/project.godot", "config_version=5\n[application]\nconfig/name=\"checktest\"\n")
	_write(_ROOT_USER + "/bad.gd", "extends Node\nvar = 5\n")          # parse error: missing var name
	_write(_ROOT_USER + "/good.gd", "extends Node\nvar x: int = 5\n")  # clean


func after_test() -> void:
	_rmtree(_ROOT_USER)
	super.after_test()


func _make_checker(root_abs: String) -> GdScriptChecker:
	var checker: GdScriptChecker = _mount(GdScriptChecker.new())
	checker.setup(func() -> String: return OS.get_executable_path(), func() -> String: return root_abs)
	checker.checked.connect(func(path: String, diags: Array[Diagnostic]) -> void:
		_captured_path = path
		_captured = diags
		_got = true)
	return checker


func test_reports_error_for_broken_script() -> void:
	var root := ProjectSettings.globalize_path(_ROOT_USER)
	var checker := _make_checker(root)
	checker.check(root + "/bad.gd")
	assert_true(await _await_until(func() -> bool: return _got, 30000), "checker did not emit in time")
	assert_eq(_captured_path, root + "/bad.gd")
	assert_not_empty(_captured)
	assert_eq(_captured[0].severity, Diagnostic.Severity.ERROR)


func test_clean_script_has_no_diagnostics() -> void:
	var root := ProjectSettings.globalize_path(_ROOT_USER)
	var checker := _make_checker(root)
	checker.check(root + "/good.gd")
	assert_true(await _await_until(func() -> bool: return _got, 30000), "checker did not emit in time")
	assert_empty(_captured)


func test_ignores_path_outside_root() -> void:
	var checker := _make_checker(ProjectSettings.globalize_path(_ROOT_USER))
	checker.check("C:/somewhere/else/x.gd")  # outside root -> no-op, no emit
	# Give it a few frames; it must NOT have emitted.
	await _await_frames(5)
	assert_false(_got)
