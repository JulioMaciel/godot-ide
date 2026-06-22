class_name NewLineSugar
## Pure: on an otherwise-empty line, a typed prefix auto-expands to the keyword the user predictably
## wants next (expand on a unique match). The curated table maps the exact prefix → [expansion, caret
## offset within the expansion where typing should continue]. Returns {text, caret} or {} for a
## non-trigger. Trade-off: single-letter triggers (v, f) win over identifiers that start the same on
## a fresh line — intentional per the requested behaviour; gated by a setting at the call site.

const _TABLE := {
	"v": ["var ", 4],
	"co": ["const ", 6],
	"cl": ["class ", 6],
	"f": ["func () -> void:", 5],   # caret before "(" → type the name; return type forced to void
	"ret": ["return ", 7],
	"en": ["enum ", 5],
	"sig": ["signal ", 7],
	"ext": ["extends ", 8],
	"st": ["static ", 7],
	"fo": ["for ", 4],
	"wh": ["while ", 6],
	"mat": ["match ", 6],
	"el": ["else:", 5],
	"if": ["if :", 3],         # caret before ":" → type the condition
}

static func expand(prefix: String) -> Dictionary:
	if not _TABLE.has(prefix):
		return {}
	var entry: Array = _TABLE[prefix]
	var text: String = entry[0]
	var caret: int = entry[1]
	return {text = text, caret = caret}

# A `func` header line; group 1 is the optional return type (`-> Type`). Used to find the
# return type of the function enclosing a `ret` expansion.
static var _re_func_header := RegEx.create_from_string(
	"^\\s*(?:static\\s+)?func\\s+[A-Za-z_]\\w*\\s*\\(.*\\)\\s*(?:->\\s*([A-Za-z_][\\w.]*))?\\s*:")

## Enriches the `ret` expansion with the enclosing function's return type: inside a `func … -> T:`
## whose `T` is non-void and has a known default, `ret` expands to `return <default>` (e.g. `return 0`)
## instead of a bare `return `. `text_above` is the buffer text strictly above the `ret` line;
## `indent_width` is that line's indent in characters. Returns the {text, caret} shape (caret at the
## end, ready to overwrite the seeded default), or {} when there's no enclosing typed func — the
## caller then falls back to the plain `ret` → `return ` table entry.
static func ret_with_default(text_above: String, indent_width: int) -> Dictionary:
	var lines := text_above.split("\n")
	for i in range(lines.size() - 1, -1, -1):
		var line: String = lines[i]
		if line.strip_edges().is_empty():
			continue
		var indent_len := line.length() - line.strip_edges(true, false).length()
		if indent_len >= indent_width:
			continue  # same/deeper block — not the enclosing header
		var m := _re_func_header.search(line)
		if m == null:
			continue  # a shallower control block (if/for/class) — keep climbing to the func header
		var ret_type := m.get_string(1)
		if ret_type.is_empty():
			return {}  # the enclosing func is untyped → bare `return `
		var default_value := ReturnDefaults.value_for(ret_type)
		if default_value.is_empty():
			return {}  # explicit `-> void`
		var expansion := "return " + default_value
		return {text = expansion, caret = expansion.length()}
	return {}
