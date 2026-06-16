class_name SearchMatch
extends RefCounted
## One project-search hit: where it is and the line it sits on (for the results preview).

var path: String
var line: int
var column: int
var preview: String

func _init(p_path: String, p_line: int, p_column: int, p_preview: String) -> void:
	path = p_path
	line = p_line
	column = p_column
	preview = p_preview
