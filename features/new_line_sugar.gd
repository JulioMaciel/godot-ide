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
