class_name ScrollAnchor
extends RefCounted
## Pins a TextEdit's first visible line across a multi-line edit. The sugar transforms that ADD
## lines (strenum / var-value / return-type expansion, trait-block insert) move the caret down, after
## which CodeEdit re-scrolls so the edited line drifts toward the viewport bottom — shifting the top
## visible line and the scrollbar. The user prefers the top to stay put: lines added should grow
## downward (only the LAST visible line moves), not drag the whole view. This captures the visible
## line range BEFORE the edit and re-pins the top after, nudging down only the minimum needed when
## the post-edit caret would otherwise fall below the original bottom (so the caret never hides).
##
## It decides purely from the pre-edit range + the post-edit caret line — never from scroll values
## read back after the edit, which update deferred and race a synchronous restore. Single
## responsibility: scroll preservation, no edit logic.

var _editor: TextEdit
var _first: int
var _last: int

func _init(editor: TextEdit) -> void:
	_editor = editor
	_first = editor.get_first_visible_line()
	_last = editor.get_last_full_visible_line()

## Re-pins the originally-first-visible line. The viewport height is unchanged, so its last full
## visible line is back to the captured `_last`; if the caret ended up past that (an edit on/near the
## bottom edge), scroll the minimum to make the caret the last visible line — otherwise the top holds.
func restore() -> void:
	_editor.set_line_as_first_visible(_first)
	if _editor.get_caret_line() > _last:
		_editor.set_line_as_last_visible(_editor.get_caret_line())
