class_name NavigationHistory
extends RefCounted
## A single browser-style navigation list of cursor focus points (file + caret) with a current-
## position index — NOT two stacks. The two-stack "pop one / push current onto the other" design made
## repeated Back ping-pong; an index that just moves left/right makes Back walk strictly older.
##
## `push` records a new location: it discards any forward history beyond the current index (a fresh
## navigation invalidates "forward", like a browser) and points the index at the new entry. `back`/
## `forward` only move the index, returning the entry now under it.

const _MAX_ENTRIES := 100

var _entries: Array[FocusPoint] = []
var _index: int = -1  # points at the "current" entry; -1 when empty

## Records a new location: truncates anything after the current index (forward history), appends, and
## points the index at it. Capped to _MAX_ENTRIES, dropping the oldest.
func push(path: String, caret: Vector2i) -> void:
	while _entries.size() > _index + 1:
		_entries.pop_back()
	_entries.append(FocusPoint.new(path, caret))
	_index = _entries.size() - 1
	if _entries.size() > _MAX_ENTRIES:
		_entries.pop_front()
		_index -= 1

## The entry the index currently points at (where we are in the list), or null when empty.
func current() -> FocusPoint:
	return _entries[_index] if _index >= 0 else null

func can_go_back() -> bool:
	return _index > 0

func can_go_forward() -> bool:
	return _index >= 0 and _index < _entries.size() - 1

## Steps one entry older and returns it (null when already at the oldest).
func back() -> FocusPoint:
	if not can_go_back():
		return null
	_index -= 1
	return _entries[_index]

## Steps one entry newer and returns it (null when already at the newest).
func forward() -> FocusPoint:
	if not can_go_forward():
		return null
	_index += 1
	return _entries[_index]

func clear() -> void:
	_entries.clear()
	_index = -1
