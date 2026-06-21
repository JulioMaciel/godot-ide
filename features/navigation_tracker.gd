class_name NavigationTracker
extends RefCounted
## Bridges editor cursor activity to a NavigationHistory for Navigate Back/Forward, following the
## VSCode/Rider model: history records cursor JUMPS, not every keystroke. A jump is a switch to a
## different file/tab/panel, OR a large caret move within the same file (>= JUMP_LINE_THRESHOLD
## lines); small line-by-line moves just follow the cursor. The shell feeds `note()` from every
## cursor event of whichever view is focused — in ANY split panel — so the history spans panels and
## intra-file positions, not just the primary panel's tab switches.
##
## It keeps its own "current location" (path + caret) rather than reading a live view, so a recorded
## point survives the originating view being freed (preview-tab replacement frees the outgoing view
## before the new document activates).

## A same-file caret move of at least this many lines counts as a jump worth recording; smaller moves
## (typing, arrowing) just follow the cursor. Mirrors the "significant move" heuristic of VSCode/Rider.
const JUMP_LINE_THRESHOLD := 10

var _history := NavigationHistory.new()
var _path: String = ""
var _caret: Vector2i = Vector2i.ZERO
var _suppressed: bool = false

## True while the shell performs a programmatic jump (Back/Forward, F12, search result, session
## restore): the resulting cursor events update the tracked location WITHOUT recording new history.
func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed

## Reports the current focused location — from a caret move, a tab switch, or a panel focus change.
## Records the previous location into back-history when this is a jump (a different file, or a
## same-file move of >= JUMP_LINE_THRESHOLD lines); a small same-file move just follows the cursor.
func note(path: String, caret: Vector2i) -> void:
	if path.is_empty():
		return
	if _path.is_empty():            # first location seen — nothing to record from yet
		_path = path
		_caret = caret
		return
	if path == _path:
		if caret == _caret:
			return                  # no movement
		if absi(caret.x - _caret.x) < JUMP_LINE_THRESHOLD:
			_caret = caret          # small same-file move — just follow the cursor
			return
	if not _suppressed:
		_history.mark(_path, _caret)   # a jump: record where we came FROM
	_path = path
	_caret = caret

## Forces a record of the current location regardless of jump distance — for explicit navigation
## commands (F12 / search result) that should always be undoable even over a short same-file hop.
func record_current() -> void:
	if not _path.is_empty():
		_history.mark(_path, _caret)

func back() -> FocusPoint:
	return _history.back(_path, _caret)

func forward() -> FocusPoint:
	return _history.forward(_path, _caret)

func can_go_back() -> bool:
	return _history.can_go_back()

func can_go_forward() -> bool:
	return _history.can_go_forward()
