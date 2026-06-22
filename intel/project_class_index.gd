class_name ProjectClassIndex
extends RefCounted
## Scans a project folder for `class_name` declarations, mapping each global class
## to its source file and base type. Built once when a project is opened.

var _path_by_name: Dictionary[String, String] = {}
var _name_by_path: Dictionary[String, String] = {}  # reverse of _path_by_name (O(1) path → class_name)
var _base_by_name: Dictionary[String, String] = {}
var _strenum: Dictionary[String, bool] = {}     # class names declared in the strenum/ folder
var _strenum_dir: String = ""                   # <root>/strenum — a class_name here is a string-enum

func build(root_dir: String) -> void:
	_path_by_name.clear()
	_name_by_path.clear()
	_base_by_name.clear()
	_strenum.clear()
	_strenum_dir = root_dir.path_join("strenum") if not root_dir.is_empty() else ""
	if not root_dir.is_empty() and DirAccess.dir_exists_absolute(root_dir):
		_scan_dir(root_dir)

## Class names that are string-enum holders — a `class_name` file under `strenum/` (subset of class_names()).
func strenum_names() -> PackedStringArray:
	var result := PackedStringArray()
	for name_str in _strenum:
		result.append(name_str)
	return result

## The `.gd` files directly under the strenum folder (for the strenum panel). Listed on demand so it
## always reflects the folder, including files added after the initial scan. Empty when no project/folder.
func strenum_paths() -> PackedStringArray:
	var result := PackedStringArray()
	if _strenum_dir.is_empty() or not DirAccess.dir_exists_absolute(_strenum_dir):
		return result
	var dir := DirAccess.open(_strenum_dir)
	if dir == null:
		return result
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.get_extension() == "gd":
			result.append(_strenum_dir.path_join(entry))
		entry = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result

## The project's strenum folder (`<root>/strenum`), or "" when no project is loaded.
func strenum_dir() -> String:
	return _strenum_dir

## True when `path` lives in the project's strenum folder (so its `class_name` is a string-enum).
func is_strenum_path(path: String) -> bool:
	if _strenum_dir.is_empty():
		return false
	return path.get_base_dir() == _strenum_dir or path.begins_with(_strenum_dir + "/")

func class_names() -> PackedStringArray:
	var result := PackedStringArray()
	for name_str in _path_by_name:
		result.append(name_str)
	return result

func path_of(class_name_str: String) -> String:
	var path: String = _path_by_name.get(class_name_str, "")
	return path

## The global class declared in `path`, or "" when the file declares none (reverse of path_of()).
func class_name_of_path(path: String) -> String:
	var declared: String = _name_by_path.get(path, "")
	return declared

## True when `class_name_str` is a generated string-enum holder.
func is_strenum(class_name_str: String) -> bool:
	return _strenum.has(class_name_str)

func base_of(class_name_str: String) -> String:
	var base: String = _base_by_name.get(class_name_str, "")
	return base

## Re-index a single file (on open/save). Removes any prior class mapped to this
## path, then re-adds the currently declared class_name, if any.
func update_file(path: String, text: String) -> void:
	var stale: Array[String] = []
	for name_str in _path_by_name:
		if _path_by_name[name_str] == path:
			stale.append(name_str)
	for name_str in stale:
		_path_by_name.erase(name_str)
		_base_by_name.erase(name_str)
		_strenum.erase(name_str)
	_name_by_path.erase(path)
	var declared := DocumentScanner.declared_class_name(text)
	if not declared.is_empty():
		_path_by_name[declared] = path
		_name_by_path[path] = declared
		_base_by_name[declared] = DocumentScanner.extends_base(text)
		if is_strenum_path(path):
			_strenum[declared] = true

func _scan_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_scan_dir(full)
			elif entry.get_extension() == "gd":
				_scan_file(full)
		entry = dir.get_next()
	dir.list_dir_end()

func _scan_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var declared := DocumentScanner.declared_class_name(text)
	if declared.is_empty():
		return
	_path_by_name[declared] = path
	_name_by_path[path] = declared
	_base_by_name[declared] = DocumentScanner.extends_base(text)
	if is_strenum_path(path):
		_strenum[declared] = true
