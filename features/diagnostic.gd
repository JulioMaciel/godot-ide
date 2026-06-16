class_name Diagnostic
extends RefCounted
## One problem reported for a script: a severity, a 0-based line, a message, and the file it
## belongs to. Produced by DiagnosticParser from the GDScript compiler's `--check-only`
## output; consumed by the inline marks + problems panel. Pure data.

enum Severity { ERROR, WARNING }

var severity: int
var line: int            # 0-based (CodeEdit line index)
var message: String
var file_path: String    # absolute path (set by the checker)
var res_path: String     # `res://…` path as reported (used to filter to the checked file)

func _init(p_severity: int, p_line: int, p_message: String, p_res_path: String = "") -> void:
	severity = p_severity
	line = p_line
	message = p_message
	res_path = p_res_path

func is_error() -> bool:
	return severity == Severity.ERROR
