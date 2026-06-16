class_name TabStrip
extends TabBar
## Tab bar kept in sync with the DocumentStore. Owns only tab presentation;
## emits intents and lets the store decide what is open / active.

signal tab_activated(path: String)
signal tab_close_requested(path: String)

var _paths: Array[String] = []

func _ready() -> void:
	tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ALWAYS
	tab_alignment = TabBar.ALIGNMENT_LEFT
	drag_to_rearrange_enabled = true
	clip_tabs = false
	tab_selected.connect(_on_tab_selected)
	tab_close_pressed.connect(_on_tab_close_pressed)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		var idx := get_tab_idx_at_point((event as InputEventMouseButton).position)
		if idx != -1 and idx < _paths.size():
			tab_close_requested.emit(_paths[idx])
			accept_event()

func add_document(doc: EditorDocument) -> void:
	_paths.append(doc.path)
	add_tab(_title_for(doc))
	current_tab = _paths.size() - 1

func remove_document(path: String) -> void:
	var idx := _paths.find(path)
	if idx == -1:
		return
	_paths.remove_at(idx)
	remove_tab(idx)

func set_active(path: String) -> void:
	var idx := _paths.find(path)
	if idx != -1 and idx != current_tab:
		current_tab = idx

func update_modified(doc: EditorDocument) -> void:
	var idx := _paths.find(doc.path)
	if idx != -1:
		set_tab_title(idx, _title_for(doc))

func _title_for(doc: EditorDocument) -> String:
	if doc.is_modified:
		return "• " + doc.file_name()
	return doc.file_name()

func _on_tab_selected(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_activated.emit(_paths[idx])

func _on_tab_close_pressed(idx: int) -> void:
	if idx >= 0 and idx < _paths.size():
		tab_close_requested.emit(_paths[idx])
