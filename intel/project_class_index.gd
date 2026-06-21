class_name ProjectClassIndex
extends RefCounted
## Scans a project folder for `class_name` declarations, mapping each global class
## to its source file and base type. Built once when a project is opened.

var _path_by_name: Dictionary[String, String] = {}
var _name_by_path: Dictionary[String, String] = {}  # reverse of _path_by_name (O(1) path → class_name)
var _base_by_name: Dictionary[String, String] = {}
var _strenum: Dictionary[String, bool] = {}     # class names that are string-enum holders
var _inner_strenum: Dictionary[String, bool] = {}  # qualified "Container.Inner" string-enum holders

func build(root_dir: String) -> void:
	_path_by_name.clear()
	_name_by_path.clear()
	_base_by_name.clear()
	_strenum.clear()
	_inner_strenum.clear()
	if not root_dir.is_empty() and DirAccess.dir_exists_absolute(root_dir):
		_scan_dir(root_dir)

## Class names that are generated string-enum holders (a subset of class_names()).
func strenum_names() -> PackedStringArray:
	var result := PackedStringArray()
	for name_str in _strenum:
		result.append(name_str)
	return result

## Qualified inner-class string-enum holders ("Container.Inner", e.g. "Enums.Quality").
func inner_strenum_names() -> PackedStringArray:
	var result := PackedStringArray()
	for name_str in _inner_strenum:
		result.append(name_str)
	return result

## True when "Container.Inner" is an inner-class string-enum holder.
func is_inner_strenum(qualified: String) -> bool:
	return _inner_strenum.has(qualified)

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
		_clear_inner_strenum(name_str)
	_name_by_path.erase(path)
	var declared := DocumentScanner.declared_class_name(text)
	if not declared.is_empty():
		_path_by_name[declared] = path
		_name_by_path[path] = declared
		_base_by_name[declared] = DocumentScanner.extends_base(text)
		if DocumentScanner.is_string_enum_holder(text):
			_strenum[declared] = true
		for inner in DocumentScanner.inner_strenum_classes(text):
			_inner_strenum[declared + "." + inner] = true

## Drops every qualified inner-class strenum entry under container `container`.
func _clear_inner_strenum(container: String) -> void:
	var prefix := container + "."
	var stale: Array[String] = []
	for key in _inner_strenum:
		if key.begins_with(prefix):
			stale.append(key)
	for key in stale:
		_inner_strenum.erase(key)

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
	if DocumentScanner.is_string_enum_holder(text):
		_strenum[declared] = true
	for inner in DocumentScanner.inner_strenum_classes(text):
		_inner_strenum[declared + "." + inner] = true
