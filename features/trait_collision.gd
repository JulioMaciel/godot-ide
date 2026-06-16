class_name TraitCollision
## Pure: detects member-name collisions introduced by imported trait mirrors. A mirror member whose
## name also appears in the host's own (non-trait) members — or in an earlier mirror — would be a
## duplicate declaration (the compiler flags it red on save; this surfaces it as a yellow warning
## as you type, naming the trait so the cause is obvious). No state.
##
## Limitation: a trait *defined* in the same file does not count as a host-own member (def blocks are
## skipped), so a mirror colliding with a same-file trait definition isn't flagged here — a rare case
## the compiler still catches on save.

static func check(text: String) -> Array[Diagnostic]:
	var blocks := TraitBlockParser.parse(text)
	if blocks.is_empty():
		return []
	var lines := text.split("\n")
	var in_block := _block_lines(blocks)
	# Names already occupied: start with the host's own members (declared outside every trait block).
	var taken: Dictionary[String, bool] = {}
	for i in lines.size():
		if in_block.has(i):
			continue
		var name := DocumentScanner.member_at_line(GdCodeMask.code_only(lines[i]))
		if not name.is_empty():
			taken[name] = true
	# Walk mirrors in document order: a member colliding with an occupied name is flagged; otherwise
	# it joins the occupied set so a later mirror reusing the name is caught too.
	var out: Array[Diagnostic] = []
	for block in blocks:
		if not block.is_mirror():
			continue
		for offset in range(block.start_line + 1, block.end_line):
			var name := DocumentScanner.member_at_line(GdCodeMask.code_only(lines[offset]))
			if name.is_empty():
				continue
			if taken.has(name):
				out.append(Diagnostic.new(Diagnostic.Severity.WARNING, offset,
					"Member '%s' from trait '%s' collides with an existing declaration." % [name, block.trait_name]))
			else:
				taken[name] = true
	return out

## Set of every line index inside any trait block (definitions and mirrors), used to exclude trait
## bodies when collecting the host's own members.
static func _block_lines(blocks: Array[TraitBlock]) -> Dictionary[int, bool]:
	var s: Dictionary[int, bool] = {}
	for block in blocks:
		for i in range(block.start_line, block.end_line + 1):
			s[i] = true
	return s
