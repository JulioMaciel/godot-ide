class_name TraitBlockParser
## Pure scanner for `#region @trait ...` blocks. A *definition* header is
## `#region @trait Name`; a *mirror* header is `#region @trait Name (from res://path.gd)`.
## Returns TraitBlocks with their line spans + body text. No state.

# Header: captures the trait name (g1) and, for a mirror, the source path (g2).
static var _re_header := RegEx.create_from_string(
	"^\\s*#region\\s+@trait\\s+([A-Za-z_]\\w*)\\s*(?:\\(from\\s+([^)]+)\\))?\\s*$")
static var _re_end := RegEx.create_from_string("^\\s*#endregion\\b")

## All trait blocks (definitions and mirrors) in document order.
static func parse(text: String) -> Array[TraitBlock]:
	var blocks: Array[TraitBlock] = []
	var lines := text.split("\n")
	var i := 0
	while i < lines.size():
		var header := _re_header.search(lines[i])
		if header == null:
			i += 1
			continue
		var start := i
		var j := i + 1
		while j < lines.size() and _re_end.search(lines[j]) == null and _re_header.search(lines[j]) == null:
			j += 1
		if j < lines.size() and _re_end.search(lines[j]) != null:
			blocks.append(TraitBlock.new(header.get_string(1), _join(lines, start + 1, j), header.get_string(2), start, j))
			i = j + 1
		else:
			i = start + 1  # unterminated region — skip the header, keep scanning
	return blocks

static func definitions(text: String) -> Array[TraitBlock]:
	var out: Array[TraitBlock] = []
	for block in parse(text):
		if not block.is_mirror():
			out.append(block)
	return out

static func mirrors(text: String) -> Array[TraitBlock]:
	var out: Array[TraitBlock] = []
	for block in parse(text):
		if block.is_mirror():
			out.append(block)
	return out

static func _join(lines: PackedStringArray, from: int, to: int) -> String:
	var part := PackedStringArray()
	for k in range(from, to):
		part.append(lines[k])
	return "\n".join(part)
