extends "res://tests/framework/test_case.gd"
## Covers DiagnosticParser.parse — pairs a `SCRIPT ERROR:`/`WARNING:` message with the
## following `(res://…:line)` location, stores the line 0-based, and ignores locationless
## frames.


func test_parses_error_with_location() -> void:
	var output := "SCRIPT ERROR: Parse Error: Expected expression.\n   at: GDScript::reload (res://foo.gd:7)"
	var diags := DiagnosticParser.parse(output)
	assert_size(diags, 1)
	var d := diags[0]
	assert_eq(d.severity, Diagnostic.Severity.ERROR)
	assert_eq(d.line, 6)  # 1-based 7 -> 0-based 6
	assert_eq(d.message, "Expected expression.")  # "Parse Error:" prefix stripped
	assert_eq(d.res_path, "res://foo.gd")


func test_parses_warning_severity() -> void:
	var output := "WARNING: Unused variable.\n   at: (res://bar.gd:3)"
	var diags := DiagnosticParser.parse(output)
	assert_size(diags, 1)
	assert_eq(diags[0].severity, Diagnostic.Severity.WARNING)
	assert_eq(diags[0].line, 2)


func test_ignores_messages_without_location() -> void:
	# Engine-internal frames / summary lines have no res:// location and must be dropped.
	var output := "SCRIPT ERROR: something\n   at: core/object.cpp:1\nFailed to load script"
	assert_empty(DiagnosticParser.parse(output))


func test_empty_output_yields_no_diagnostics() -> void:
	assert_empty(DiagnosticParser.parse(""))
