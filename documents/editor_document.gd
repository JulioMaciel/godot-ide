class_name EditorDocument
extends RefCounted
## Pure data for one open file. No UI, no LSP knowledge.

var path: String
var text: String
var is_modified: bool
var language_id: StringName
var lsp_version: int

func _init(p_path: String, p_text: String, p_language_id: StringName = &"gdscript") -> void:
	path = p_path
	text = p_text
	is_modified = false
	language_id = p_language_id
	lsp_version = 1

## Returns the file name component, used for tab titles.
func file_name() -> String:
	return path.get_file()

## File name without its extension — used for tab/tree labels (the `.gd` is redundant).
func display_name() -> String:
	return path.get_file().get_basename()
