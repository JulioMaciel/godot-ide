class_name NavigationTracker
extends RefCounted
## Bridges editor cursor activity to a single shared NavigationHistory for Navigate Back/Forward,
## following the VSCode/Rider model. The shell feeds `note()` from EVERY cursor event of whichever
## view is focused in ANY split panel, so the history is one global timeline spanning files,
## panels and intra-file positions — not per-panel and not tab-only.
##
## A new entry is recorded on a JUMP: a switch to a different file/panel, or a same-file caret move of
## >= JUMP_LINE_THRESHOLD lines. Small line-by-line moves just follow the cursor. Crucially, a note
## that lands on the entry the index already points at (a Back/Forward jump settling, or re-reporting
## the current spot) does NOT fork the history — that, plus the index-based NavigationHistory, is what
## makes repeated Back walk strictly older instead of ping-ponging.

const JUMP_LINE_THRESHOLD := 10

var _history := NavigationHistory.new()
var _last_path: String = ""
var _last_caret: Vector2i = Vector2i.ZERO
var _suppressed: bool = false

## True while the shell performs a programmatic jump (Back/Forward, F12, search, session restore): a
## cursor event then only updates the tracked cursor, never recording.
func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed

## Reports the focused location (caret move / tab switch / panel focus). Records a new entry on a jump
## from the previous cursor position, unless it lands on the current entry (Back/Forward settling).
func note(path: String, caret: Vector2i) -> void:
	if path.is_empty():
		return
	if _suppressed:
		_last_path = path
		_last_caret = caret
		return
	if _last_path.is_empty():
		_record(path, caret)
		return
	var is_jump := path != _last_path or absi(caret.x - _last_caret.x) >= JUMP_LINE_THRESHOLD
	_last_path = path
	_last_caret = caret
	if is_jump:
		_record(path, caret)

## Forces an entry for an explicit navigation origin/target (F12 / search) regardless of jump distance.
func record(path: String, caret: Vector2i) -> void:
	if not path.is_empty():
		_record(path, caret)

## Replaces the whole history with a single entry — used after session restore (restoring tabs isn't
## navigation, so it must not seed a back-trail through the reopened files).
func reset_to(path: String, caret: Vector2i) -> void:
	_history.clear()
	_last_path = path
	_last_caret = caret
	if not path.is_empty():
		_history.push(path, caret)

func back() -> FocusPoint:
	return _sync(_history.back())

func forward() -> FocusPoint:
	return _sync(_history.forward())

func can_go_back() -> bool:
	return _history.can_go_back()

func can_go_forward() -> bool:
	return _history.can_go_forward()

# --- internals --------------------------------------------------------------

## Pushes a new entry unless it equals the one the index already points at (don't fork on a no-op).
func _record(path: String, caret: Vector2i) -> void:
	_last_path = path
	_last_caret = caret
	var cur := _history.current()
	if cur != null and cur.path == path and cur.caret == caret:
		return
	_history.push(path, caret)

## Tracks the cursor to a Back/Forward result immediately, so a follow-up small move isn't misread as
## a jump from the stale pre-jump position.
func _sync(point: FocusPoint) -> FocusPoint:
	if point != null:
		_last_path = point.path
		_last_caret = point.caret
	return point
