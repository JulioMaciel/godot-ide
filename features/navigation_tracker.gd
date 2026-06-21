class_name NavigationTracker
extends RefCounted
## Bridges "active document changed" events to a NavigationHistory for the Navigate Back/Forward
## shortcuts. It remembers the currently-active location (path + caret) and, on each switch, records
## the one being LEFT into back-history.
##
## Why it tracks its own "current" instead of reading the live editor view: opening a file in the
## single reusable preview tab CLOSES (frees) the previously-previewed view *before* the new document
## activates — so by the time the switch fires, the outgoing view is already gone. Keeping the leaving
## location here (updated as the caret moves) makes recording independent of the view's lifetime.

var _history := NavigationHistory.new()
var _current_path: String = ""
var _current_caret: Vector2i = Vector2i.ZERO

## Keeps the live caret of the active document so the leaving location is recorded accurately even
## after that document's view is freed (preview-tab replacement). No-op for non-active documents.
func on_caret_moved(path: String, caret: Vector2i) -> void:
	if path == _current_path:
		_current_caret = caret

## Call when the active document changes to `path`. Records the previously-active location into
## back-history first (unless `suppress` — a history jump or session restore in progress, neither of
## which is a user navigation). Always updates the tracked "current" so the next switch records this.
func on_activated(path: String, caret: Vector2i, suppress: bool) -> void:
	if not suppress and not _current_path.is_empty() and _current_path != path:
		_history.mark(_current_path, _current_caret)
	_current_path = path
	_current_caret = caret

## Explicitly record the current location — for a same-file jump (e.g. F12 to a definition in the
## same file) that changes the caret without firing an active-document change.
func record_current() -> void:
	if not _current_path.is_empty():
		_history.mark(_current_path, _current_caret)

## Pops the previous location (null when none), pushing the current one onto forward-history.
func back() -> FocusPoint:
	return _history.back(_current_path, _current_caret)

## Pops the next location (null when none), pushing the current one onto back-history.
func forward() -> FocusPoint:
	return _history.forward(_current_path, _current_caret)

func can_go_back() -> bool:
	return _history.can_go_back()

func can_go_forward() -> bool:
	return _history.can_go_forward()
