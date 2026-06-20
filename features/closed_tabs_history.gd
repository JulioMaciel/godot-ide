class_name ClosedTabsHistory
extends RefCounted
## LIFO stack of recently user-closed file tabs (path + last-known caret), backing the
## "Reopen Closed Tab" shortcut. Re-closing an already-tracked path bumps it to the most-recent
## slot rather than duplicating it; the stack is capped so a long session can't grow it unbounded.

const _MAX_ENTRIES := 50

var _paths: Array[String] = []
var _carets: Dictionary[String, Vector2i] = {}

## Records a close, most recent at the end.
func record(path: String, caret: Vector2i) -> void:
	_paths.erase(path)
	_paths.append(path)
	_carets[path] = caret
	if _paths.size() > _MAX_ENTRIES:
		_carets.erase(_paths.pop_front())

## Pops the most recent closed path for which `is_open` returns false (skipping — and discarding —
## any already open elsewhere). Returns "" once the history is exhausted.
func pop_next(is_open: Callable) -> String:
	while not _paths.is_empty():
		var path: String = _paths.pop_back()
		if not is_open.call(path):
			return path
		_carets.erase(path)
	return ""

## Last-known caret for `path` (Vector2i.ZERO if untracked).
func caret_of(path: String) -> Vector2i:
	return _carets.get(path, Vector2i.ZERO)

## Drops `path` from history (call after successfully reopening it).
func forget(path: String) -> void:
	_paths.erase(path)
	_carets.erase(path)
