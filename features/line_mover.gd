class_name LineMover
## Pure block line-move logic for the move-line-up / move-line-down feature (Alt+Up / Alt+Down).
## Operates on a plain array of line strings and a target block range — holds no editor state, so it's
## fully unit-testable in isolation. CodeEditorView extracts the buffer lines + the focused block,
## calls `move`, then re-sets the changed window and shifts the caret/selection by the same step.

const UP := -1
const DOWN := 1

## Moves the inclusive line block [from_line, to_line] one row in `direction` (UP / DOWN), swapping it
## with the single adjacent line. Returns { "lines": PackedStringArray, "from": int, "to": int } — the
## full new arrangement and the block's new range — or an empty Dictionary when the move can't happen
## (the block is already at the top for UP / bottom for DOWN, or the input range is invalid).
static func move(lines: PackedStringArray, from_line: int, to_line: int, direction: int) -> Dictionary:
	if from_line < 0 or to_line >= lines.size() or from_line > to_line:
		return {}
	var out := PackedStringArray()
	if direction == UP:
		if from_line == 0:
			return {}
		for i in range(0, from_line - 1):
			out.append(lines[i])
		for i in range(from_line, to_line + 1):
			out.append(lines[i])
		out.append(lines[from_line - 1])  # the line above relocates to just below the block
		for i in range(to_line + 1, lines.size()):
			out.append(lines[i])
		return {"lines": out, "from": from_line - 1, "to": to_line - 1}
	if direction == DOWN:
		if to_line == lines.size() - 1:
			return {}
		for i in range(0, from_line):
			out.append(lines[i])
		out.append(lines[to_line + 1])  # the line below relocates to just above the block
		for i in range(from_line, to_line + 1):
			out.append(lines[i])
		for i in range(to_line + 2, lines.size()):
			out.append(lines[i])
		return {"lines": out, "from": from_line + 1, "to": to_line + 1}
	return {}
