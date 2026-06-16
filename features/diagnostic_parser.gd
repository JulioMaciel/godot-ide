class_name DiagnosticParser
## Pure parser for GDScript `--check-only` console output. The compiler prints a two-line
## block per problem — a message line then a location line:
##
##   SCRIPT ERROR: Parse Error: Expected expression ... after "=".
##      at: GDScript::reload (res://path.gd:2)
##
## We pair each `SCRIPT ERROR:`/`WARNING:` message with the following `(res://…:line)`
## location and emit a Diagnostic (line stored 0-based). Lines without a `res://` location
## (engine-internal `.cpp` frames, the "Failed to load script" summary) are ignored. No state.

static var _re_error := RegEx.create_from_string("^\\s*SCRIPT ERROR:\\s*(.*)$")
static var _re_warning := RegEx.create_from_string("^\\s*WARNING:\\s*(.*)$")
static var _re_location := RegEx.create_from_string("\\(\\s*res://([^:)]+):(\\d+)\\s*\\)")

static func parse(output: String) -> Array[Diagnostic]:
	var diagnostics: Array[Diagnostic] = []
	var pending_message := ""
	var pending_severity := Diagnostic.Severity.ERROR
	var has_pending := false
	for raw in output.split("\n"):
		var err := _re_error.search(raw)
		if err != null:
			pending_message = _clean(err.get_string(1))
			pending_severity = Diagnostic.Severity.ERROR
			has_pending = true
			continue
		var warn := _re_warning.search(raw)
		if warn != null:
			pending_message = _clean(warn.get_string(1))
			pending_severity = Diagnostic.Severity.WARNING
			has_pending = true
			continue
		var loc := _re_location.search(raw)
		if loc != null and has_pending:
			var line_1based := loc.get_string(2).to_int()
			diagnostics.append(Diagnostic.new(pending_severity, maxi(0, line_1based - 1),
				pending_message, "res://" + loc.get_string(1)))
			has_pending = false
	return diagnostics

## Strips the redundant "Parse Error:" prefix the compiler prepends to syntax messages.
static func _clean(message: String) -> String:
	var m := message.strip_edges()
	if m.begins_with("Parse Error:"):
		m = m.substr("Parse Error:".length()).strip_edges()
	return m
