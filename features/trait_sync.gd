class_name TraitSync
## Pure: rewrites every mirror block in a document so its body matches the current canonical
## definition (and refreshes the `(from ...)` source path). Mirrors of unknown traits (no
## definition) are left untouched. Returns the new text (unchanged when nothing differs).

static func apply(text: String, bodies: Dictionary[String, String], sources: Dictionary[String, String]) -> String:
	var mirrors := TraitBlockParser.mirrors(text)
	if mirrors.is_empty():
		return text
	var lines := text.split("\n")
	# Splice from the bottom up so earlier line indices stay valid as blocks are replaced.
	mirrors.reverse()
	var changed := false
	for block in mirrors:
		if not bodies.has(block.trait_name):
			continue
		var new_source: String = sources.get(block.trait_name, block.source_path)
		var new_block := TraitMirror.block_text(block.trait_name, bodies[block.trait_name], new_source)
		if new_block == _slice(lines, block.start_line, block.end_line):
			continue
		changed = true
		lines = _splice(lines, block.start_line, block.end_line, new_block)
	return "\n".join(lines) if changed else text

static func _slice(lines: PackedStringArray, from: int, to: int) -> String:
	var part := PackedStringArray()
	for i in range(from, to + 1):
		part.append(lines[i])
	return "\n".join(part)

static func _splice(lines: PackedStringArray, from: int, to: int, replacement: String) -> PackedStringArray:
	var out := PackedStringArray()
	for i in from:
		out.append(lines[i])
	for r in replacement.split("\n"):
		out.append(r)
	for i in range(to + 1, lines.size()):
		out.append(lines[i])
	return out
