class_name MemberCollision
## Pure in-process lint that flags two members declared with the same name in the **same class
## scope** — e.g. a `var foo` and a `func foo()` on the same class — a duplicate declaration the
## GDScript compiler rejects outright. We surface it as an ERROR as you type, on the *second* (and
## any later) declaration, naming the kind and line of the first so the conflict is obvious.
##
## Scoping is indent-based: the file's column-0 members form the main class scope, and every inner
## `class X:` body is its own independent scope (a name may be reused across scopes). Only *direct*
## members count — a line is a member only when its indent equals its class's body indent, so a `var`
## that is actually a local inside a `func` body (deeper indent) never collides with a real member.
## Lines are masked via GdCodeMask so a name in a comment/string never trips. No state.

## One open class scope: the indent at which its direct members sit and the names already declared
## in it (name -> {kind, line}). `body_indent == -1` means "just opened, body indent not yet seen".
class _Scope:
	var header_indent: int
	var body_indent: int
	var names: Dictionary[String, Dictionary] = {}

	func _init(p_header_indent: int, p_body_indent: int) -> void:
		header_indent = p_header_indent
		body_indent = p_body_indent

static func check(text: String) -> Array[Diagnostic]:
	var out: Array[Diagnostic] = []
	var lines := text.split("\n")
	# Stack of open scopes; the root (the file's main class) holds column-0 members and is never popped.
	var root := _Scope.new(-1, 0)
	var stack: Array[_Scope] = [root]
	for i in lines.size():
		var code := GdCodeMask.code_only(lines[i])
		if code.strip_edges().is_empty():
			continue
		var indent := _indent_len(code)
		_settle(stack, indent)
		var top := stack[stack.size() - 1]
		if indent != top.body_indent:
			continue  # deeper than a direct member (func body / nested block) — not a class member
		var decl := DocumentScanner.member_decl_at_line(code)
		if decl.is_empty():
			continue
		var name: String = decl.name
		if top.names.has(name):
			var prior: Dictionary = top.names[name]
			out.append(Diagnostic.new(Diagnostic.Severity.ERROR, i,
				"Member '%s' is already declared in this class (as a %s on line %d)." % [name, prior.kind, prior.line + 1]))
		else:
			top.names[name] = {kind = decl.kind, line = i}
		if decl.kind == "class":
			stack.append(_Scope.new(indent, -1))  # body indent resolved when its first member appears
	return out

## Pops scopes the current `indent` has dedented out of, and resolves the body indent of a freshly
## opened (still `-1`) scope from the first body line. The root scope is never popped.
static func _settle(stack: Array[_Scope], indent: int) -> void:
	while stack.size() > 1:
		var top := stack[stack.size() - 1]
		if top.body_indent == -1:
			if indent > top.header_indent:
				top.body_indent = indent  # first member of the just-opened class
				return
			stack.pop_back()  # class had an empty body — discard it
		elif indent < top.body_indent:
			stack.pop_back()
		else:
			return

static func _indent_len(line: String) -> int:
	var n := 0
	while n < line.length() and (line[n] == "\t" or line[n] == " "):
		n += 1
	return n
