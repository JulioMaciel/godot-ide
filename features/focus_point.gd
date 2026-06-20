class_name FocusPoint
extends RefCounted
## One recorded cursor location for navigation history: a file + caret position.

var path: String
var caret: Vector2i

func _init(p_path: String, p_caret: Vector2i) -> void:
	path = p_path
	caret = p_caret
