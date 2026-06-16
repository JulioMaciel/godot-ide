class_name DocumentSaver
## Writes an EditorDocument's text to disk. Single responsibility: file persistence.

static func save_to_disk(doc: EditorDocument) -> bool:
	var file := FileAccess.open(doc.path, FileAccess.WRITE)
	if file == null:
		push_warning("DocumentSaver: cannot write %s" % doc.path)
		return false
	file.store_string(doc.text)
	file.close()
	return true
