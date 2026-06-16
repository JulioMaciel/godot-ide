class_name TraitIndex
extends RefCounted
## Project-wide catalog of trait *definitions* (`#region @trait Name` living in their own
## file), keyed by trait name. Built from the project's .gd files (live buffers when open),
## refreshed per file on save. The single source of truth for what a trait's body is.

var _bodies: Dictionary[String, String] = {}      # trait name -> canonical body text
var _sources: Dictionary[String, String] = {}     # trait name -> defining file path
var _text_provider := Callable()

func set_text_provider(provider: Callable) -> void:
	_text_provider = provider

func build(root_dir: String) -> void:
	_bodies.clear()
	_sources.clear()
	for path in ProjectFiles.gd_files(root_dir):
		_scan(path, _read(path))

## Re-scans one file: drops definitions previously sourced from it, then re-adds.
func update_file(path: String, text: String) -> void:
	for name: String in _sources.keys():
		if _sources[name] == path:
			_bodies.erase(name)
			_sources.erase(name)
	_scan(path, text)

func names() -> PackedStringArray:
	var out := PackedStringArray()
	for name in _bodies:
		out.append(name)
	out.sort()
	return out

func has(name: String) -> bool:
	return _bodies.has(name)

func body_of(name: String) -> String:
	return _bodies.get(name, "")

func source_of(name: String) -> String:
	return _sources.get(name, "")

func bodies() -> Dictionary[String, String]:
	return _bodies.duplicate()

func sources() -> Dictionary[String, String]:
	return _sources.duplicate()

func _scan(path: String, text: String) -> void:
	for block in TraitBlockParser.definitions(text):
		_bodies[block.trait_name] = block.body
		_sources[block.trait_name] = path

func _read(path: String) -> String:
	if _text_provider.is_valid():
		var live: String = _text_provider.call(path)
		if not live.is_empty():
			return live
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text
