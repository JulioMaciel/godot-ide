class_name SessionStore
extends RefCounted
## Persists the editing session to a ConfigFile so the IDE restores it on next launch: the split
## layout tree (groups + their open files + active), plus the flat open list (back-compat / fallback)
## and per-file carets. The layout is a nested Dictionary built/consumed by the shell using the LK_*
## keys below: a leaf is {files, active}; a split is {split:true, h:bool, offset:int, children:[2]}.

const _PATH := "user://session.cfg"
const _SECTION := &"session"
const _K_OPEN := &"open_files"
const _K_ACTIVE := &"active_file"
const _K_CARETS := &"carets"
const _K_LAYOUT := &"layout"

# Layout-tree node keys (data inside the stored Variant blob).
const LK_SPLIT := &"split"        # bool: this node is a split (else a leaf group)
const LK_HORIZONTAL := &"h"       # bool: HSplit (side-by-side) vs VSplit
const LK_OFFSET := &"offset"      # int: split_offset
const LK_CHILDREN := &"children"  # Array[Dictionary]: exactly two child nodes
const LK_FILES := &"files"        # PackedStringArray: a leaf group's open files (tab order)
const LK_ACTIVE := &"active"      # String: the leaf group's active file

var _config := ConfigFile.new()
var _path: String

## `p_path` defaults to the real session file; tests inject a temp path to avoid
## clobbering the user's session.
func _init(p_path: String = _PATH) -> void:
	_path = p_path

func load_session() -> void:
	_config.load(_path)

func open_files() -> PackedStringArray:
	var value: PackedStringArray = _config.get_value(_SECTION, _K_OPEN, PackedStringArray())
	return value

func active_file() -> String:
	var value: String = _config.get_value(_SECTION, _K_ACTIVE, "")
	return value

func caret_of(path: String) -> Vector2i:
	var carets: Dictionary = _config.get_value(_SECTION, _K_CARETS, {})
	var caret: Vector2i = carets.get(path, Vector2i.ZERO)
	return caret

## The saved split layout tree (empty Dictionary when none / a legacy flat session).
func layout() -> Dictionary:
	var value: Dictionary = _config.get_value(_SECTION, _K_LAYOUT, {})
	return value

func has_layout() -> bool:
	return not layout().is_empty()

func save(layout_tree: Dictionary, open_paths: PackedStringArray, active_path: String, carets: Dictionary) -> void:
	_config.set_value(_SECTION, _K_LAYOUT, layout_tree)
	_config.set_value(_SECTION, _K_OPEN, open_paths)  # back-compat / fallback restore
	_config.set_value(_SECTION, _K_ACTIVE, active_path)
	_config.set_value(_SECTION, _K_CARETS, carets)
	_config.save(_path)
