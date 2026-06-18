class_name DocumentStore
extends RefCounted
## Single source of truth for the set of open documents.
## Emits signals upward; never calls UI or feature code directly.

signal document_opened(doc: EditorDocument)
signal document_closed(path: String)
signal document_modified(doc: EditorDocument)
signal active_document_changed(doc: EditorDocument)

var _documents: Array[EditorDocument] = []
var _active_path: String = ""

func open(path: String, text: String) -> EditorDocument:
	var existing := _find(path)
	if existing != null:
		set_active(path)
		return existing
	var doc := EditorDocument.new(path, text)
	_documents.append(doc)
	document_opened.emit(doc)
	set_active(path)
	return doc

## Adds an existing EditorDocument object (moved in from another group) — preserves its text +
## modified state, unlike `open` which creates a fresh document. Becomes active.
func adopt(doc: EditorDocument) -> EditorDocument:
	var existing := _find(doc.path)
	if existing != null:
		set_active(doc.path)
		return existing
	_documents.append(doc)
	document_opened.emit(doc)
	set_active(doc.path)
	return doc

func close(path: String) -> void:
	var idx := _index_of(path)
	if idx == -1:
		return
	_documents.remove_at(idx)
	document_closed.emit(path)
	if _active_path == path:
		_active_path = ""
		if not _documents.is_empty():
			var next_idx := mini(idx, _documents.size() - 1)
			set_active(_documents[next_idx].path)

func set_active(path: String) -> void:
	if path == _active_path:
		return
	_active_path = path
	var doc := _find(path)
	if doc != null:
		active_document_changed.emit(doc)

func mark_saved(path: String) -> void:
	var doc := _find(path)
	if doc != null:
		doc.is_modified = false
		document_modified.emit(doc)

func get_active() -> EditorDocument:
	return _find(_active_path)

func get_document(path: String) -> EditorDocument:
	return _find(path)

func is_empty() -> bool:
	return _documents.is_empty()

func _find(path: String) -> EditorDocument:
	for doc in _documents:
		if doc.path == path:
			return doc
	return null

func _index_of(path: String) -> int:
	for i in _documents.size():
		if _documents[i].path == path:
			return i
	return -1
