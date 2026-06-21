class_name StrenumArgLint
## In-process lint that flags a call argument referencing the WRONG string-enum (or a non-member)
## for a strenum-bound parameter — e.g. passing `Speed.Fast` (or `Enums.Quality.Bogus`) where the
## parameter binds to `Enums.Quality`. Deliberately conservative: it only inspects arguments that
## are clearly string-enum member references (`Enums.Quality.Rare` / `Direction.north`); variables,
## literals and ordinary member chains are left untouched, so there are no false positives on values
## it can't resolve. Binding + member resolution come from CompletionEngine (the strenum authority);
## lines are masked via GdCodeMask so a reference inside a comment/string never trips the rule.

# A dotted reference (`Enums.Quality.Rare`, `Direction.north`, `node.position.x`, …). The leading
# dotted part before the final `.member` is the candidate enum; only known strenums are acted on.
static var _re_ref := RegEx.create_from_string("[A-Za-z_]\\w*(?:\\.[A-Za-z_]\\w*)+")

## Returns one WARNING per argument whose strenum reference doesn't match the bound parameter.
## `engine` supplies the binding; a null engine (no project context) yields no diagnostics.
static func check(text: String, engine: CompletionEngine) -> Array[Diagnostic]:
	var out: Array[Diagnostic] = []
	if engine == null:
		return out
	var lines := text.split("\n")
	for i in lines.size():
		var code := GdCodeMask.code_only(lines[i])
		for m in _re_ref.search_all(code):
			var diag := _check_reference(engine, text, i, m.get_start(0), m.get_string(0))
			if diag != null:
				out.append(diag)
	return out

## Diagnostic for a single dotted reference, or null when it's fine / not a strenum reference.
static func _check_reference(engine: CompletionEngine, text: String, line: int, col: int, token: String) -> Diagnostic:
	var expected := engine.expected_strenum_at(text, line, col)
	if expected.is_empty():
		return null  # not an argument bound to a strenum
	var dot := token.rfind(".")
	var enum_part := token.substr(0, dot)
	var member := token.substr(dot + 1)
	if not engine.is_known_strenum(enum_part):
		return null  # not a string-enum reference — leave it alone
	if enum_part != expected:
		return _warn(line, "'%s' is a %s value; this argument expects a %s option." % [token, enum_part, expected])
	if not (member in engine.strenum_member_values(expected)):
		return _warn(line, "'%s' is not a member of %s." % [member, expected])
	return null

static func _warn(line: int, message: String) -> Diagnostic:
	return Diagnostic.new(Diagnostic.Severity.WARNING, line, message)
