class_name QuickFix
## Pure safe auto-fixes for lint warnings. Two kinds:
##  • signals → the direct Godot 4 form (`connect("x", cb)` → `x.connect(cb)`), via SignalCallFix;
##  • a string literal that should be a StringName → insert `&` (`d["k"]` → `d[&"k"]` for a dict
##    key, `add_to_group("e")` → `add_to_group(&"e")` for a group/action/theme/meta name).
## Targets are found on the masked line (so a literal inside a string/comment is never touched).
## Returns the fixed line, or "" if nothing to fix.

static var _re_key := RegEx.create_from_string("[A-Za-z_]\\w*\\s*\\[\\s*([\"'][^\"']*[\"'])\\s*\\]")
static var _re_arg := RegEx.create_from_string("\\b(?:" + GdLinter.NAME_METHODS + ")\\s*\\(\\s*([\"'][^\"']*[\"'])")
# An untyped `var|const NAME = …` (no `:`/`:=`, not `==`) — the `=` we turn into `:=`.
static var _re_untyped := RegEx.create_from_string("^\\s*(?:@\\w+\\s+)*(?:static\\s+)?(?:var|const)\\s+\\w+\\s*=(?!=)")

static func fix_line(line: String) -> String:
	# Signals take priority: they convert to the direct form, not a StringName.
	var direct := signal_fix(line)
	return direct if not direct.is_empty() else stringname_fix(line)

## Rewrites a by-name signal call to the direct Godot 4 form (`connect("x", cb)` → `x.connect(cb)`),
## or "" when the line has no convertible signal call. Thin alias over SignalCallFix for labeling.
static func signal_fix(line: String) -> String:
	return SignalCallFix.to_direct(line)

## Inserts `&` before each string literal that should be a StringName (dict key, group/action/theme/
## meta name) on the line, or "" when there is none. Targets are found on the masked line.
static func stringname_fix(line: String) -> String:
	var masked := GdCodeMask.code_only(line)
	var offsets: Array[int] = []
	for m in _re_key.search_all(masked):
		offsets.append(m.get_start(1))
	for m in _re_arg.search_all(masked):
		offsets.append(m.get_start(1))
	if offsets.is_empty():
		return ""
	offsets.sort()
	offsets.reverse()  # insert right-to-left so earlier offsets stay valid
	var result := line
	var done: Dictionary[int, bool] = {}
	for offset in offsets:
		if done.has(offset):
			continue
		done[offset] = true
		result = result.substr(0, offset) + "&" + result.substr(offset)
	return result if result != line else ""

## Turns an untyped declaration into the inferred form: `var x = …` → `var x := …` (insert one `:`
## before the `=`). Always valid wherever the `=` form was. "" when the line isn't an untyped decl.
## Found on the masked line so an `=` inside a string/comment can't trigger it; the offset maps 1:1
## to the real line (GdCodeMask is length-preserving).
static func to_inferred_assign(line: String) -> String:
	var m := _re_untyped.search(GdCodeMask.code_only(line))
	if m == null:
		return ""
	var eq := m.get_end() - 1  # index of the matched `=`
	return line.substr(0, eq) + ":" + line.substr(eq)

## True when `line` has a fixable issue (drives whether the Quick Fix command does anything).
static func has_fix(line: String) -> bool:
	return not fix_line(line).is_empty()
