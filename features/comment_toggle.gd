class_name CommentToggle
## Pure block comment/uncomment logic for GDScript's `#` line comments. Holds no editor state —
## it operates on plain line strings, so it's fully unit-testable in isolation. Used by both
## CodeEditorView (performs the toggle edit) and LineCommentGutter (chooses the affordance glyph).

const HASH := "#"

## True when the line's first non-whitespace char is `#`. Blank lines are not "commented".
static func is_commented(line: String) -> bool:
	return line.lstrip(" \t").begins_with(HASH)

## Whether toggling the block should COMMENT it: true when any non-blank line is not yet
## commented; false when every non-blank line already is (so the toggle uncomments instead).
## An all-blank block returns false (toggling it is a no-op).
static func should_comment(lines: PackedStringArray) -> bool:
	for line in lines:
		if line.strip_edges() == "":
			continue
		if not is_commented(line):
			return true
	return false

## Inserts `# ` at the line's first non-whitespace column (indentation preserved).
static func comment_line(line: String) -> String:
	var indent_len := line.length() - line.lstrip(" \t").length()
	return line.substr(0, indent_len) + HASH + " " + line.substr(indent_len)

## Removes the leading `#` (and a single following space, if present) at the first
## non-whitespace column. A line with no leading `#` is returned unchanged.
static func uncomment_line(line: String) -> String:
	var indent_len := line.length() - line.lstrip(" \t").length()
	if not line.substr(indent_len).begins_with(HASH):
		return line
	var rest := line.substr(indent_len + HASH.length())
	if rest.begins_with(" "):
		rest = rest.substr(1)
	return line.substr(0, indent_len) + rest

## Comments or uncomments a block of lines as one unit (direction chosen by `should_comment`).
## Blank lines are left untouched when commenting; uncommenting leaves non-comment lines as-is.
static func toggle(lines: PackedStringArray) -> PackedStringArray:
	var do_comment := should_comment(lines)
	var out := PackedStringArray()
	for line in lines:
		if do_comment:
			out.append(line if line.strip_edges() == "" else comment_line(line))
		else:
			out.append(uncomment_line(line))
	return out

## The inclusive [first, last] line range a toggle targets, given the editor's selection state.
## No selection → the caret line alone. A selection ending at column 0 of its last line excludes
## that trailing line (matching how editors treat a full-line selection's tail).
static func selection_range(has_sel: bool, caret_line: int, from_line: int, to_line: int, to_col: int) -> Vector2i:
	if not has_sel:
		return Vector2i(caret_line, caret_line)
	if to_col == 0 and to_line > from_line:
		return Vector2i(from_line, to_line - 1)
	return Vector2i(from_line, to_line)
