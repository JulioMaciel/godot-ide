class_name NavigationHistory
extends RefCounted
## Browser-style back/forward stacks of cursor focus points (file + caret), backing the
## "Navigate Back" / "Navigate Forward" shortcuts. `mark()` records the position being left —
## the caller's job, before a deliberate jump or an active-document change — and discards any
## pending forward history (a fresh navigation invalidates "forward", same as a browser). `back()`/
## `forward()` mirror each other: each pops its stack and pushes the caller's current position onto
## the opposite stack, so retracing a path lands back where you started.

const _MAX_ENTRIES := 100

var _back: Array[FocusPoint] = []
var _forward: Array[FocusPoint] = []

func mark(path: String, caret: Vector2i) -> void:
	_back.append(FocusPoint.new(path, caret))
	if _back.size() > _MAX_ENTRIES:
		_back.pop_front()
	_forward.clear()

## Pops the most recent back entry (null if there is none), pushing `current` onto the forward stack.
func back(current_path: String, current_caret: Vector2i) -> FocusPoint:
	if _back.is_empty():
		return null
	_push(_forward, FocusPoint.new(current_path, current_caret))
	return _back.pop_back()

## Mirror of back(): pops the most recent forward entry, pushing `current` onto the back stack.
func forward(current_path: String, current_caret: Vector2i) -> FocusPoint:
	if _forward.is_empty():
		return null
	_push(_back, FocusPoint.new(current_path, current_caret))
	return _forward.pop_back()

func can_go_back() -> bool:
	return not _back.is_empty()

func can_go_forward() -> bool:
	return not _forward.is_empty()

func _push(stack: Array[FocusPoint], point: FocusPoint) -> void:
	stack.append(point)
	if stack.size() > _MAX_ENTRIES:
		stack.pop_front()
