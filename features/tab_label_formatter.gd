class_name TabLabelFormatter
## Pure helper: composes a tab's title text from a file's name, optional emoji icon, and the per-file
## label mode. Single source of truth for the label `Mode` set. No Settings / UI knowledge — the
## stores supply the icon + mode and TabStrip supplies pin/modified state; this just builds the string.

## How a tab label is composed for one file (per-file, persisted by TabLabelModeStore).
## NAME = name only · ICON = emoji only · BOTH = emoji + name · ICON_SHORT = emoji + snake_case initials.
enum Mode { NAME, ICON, BOTH, ICON_SHORT }

const PIN_MARKER := "📌 "
const MODIFIED_MARKER := "• "

## Builds the tab title: the label portion per `mode`, with the pin then modified markers prepended.
## Icon-requiring modes fall back to the full name when `icon` is empty, so a tab is never blank.
static func compose(name: String, icon: String, mode: int, pinned: bool, modified: bool) -> String:
	var label := _label_portion(name, icon, mode)
	if pinned:
		label = PIN_MARKER + label
	if modified:
		label = MODIFIED_MARKER + label
	return label

static func _label_portion(name: String, icon: String, mode: int) -> String:
	var has_icon := not icon.is_empty()
	match mode:
		Mode.NAME:
			return name
		Mode.ICON:
			return icon if has_icon else name
		Mode.ICON_SHORT:
			return icon + " " + initials(name) if has_icon else name
		_:  # Mode.BOTH (default)
			return icon + " " + name if has_icon else name

## snake_case / case-boundary initials of `name`, lowercased (player_controller -> "pc",
## EditorShell -> "es", main -> "m"). Always returns at least one character. A word starts at the
## first alnum, after any separator (_, -, space, …), or on a lower->Upper case rise (foo|Bar).
static func initials(name: String) -> String:
	var out := ""
	var prev_sep := true       # treat the start as following a separator
	var prev_was_lower := false
	for i in name.length():
		var ch := name[i]
		var is_alnum := (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")
		if not is_alnum:
			prev_sep = true
			continue
		var is_upper := ch >= "A" and ch <= "Z"
		if prev_sep or (is_upper and prev_was_lower):
			out += ch.to_lower()
		prev_sep = false
		prev_was_lower = not is_upper
	if out.is_empty():
		return name.substr(0, 1)
	return out
