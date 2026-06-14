extends Control
## Top-level coordinator: composes panels and wires signals between the document
## store, the UI components and (later) the LSP feature controllers. Intentionally
## thin — it holds no editing/business logic of its own (SRP).

const DEFAULT_FONT_SIZE := 15
const DEFAULT_TAB_SIZE := 4
const DEFAULT_PROJECT_DIR := "C:/Users/User/Documents/Godot/stronghold"

var _store: DocumentStore
var _tab_strip: TabStrip
var _file_tree: ProjectFileTree
var _status_bar: StatusBar
var _editor_host: Control
var _open_file_dialog: FileDialog
var _open_folder_dialog: FileDialog

var _views: Dictionary[String, CodeEditorView] = {}
var _active_view: CodeEditorView = null

var _engine: CompletionEngine
var _completion: CompletionController

var _session := SessionStore.new()
var _carets: Dictionary[String, Vector2i] = {}
var _restoring: bool = false

func _ready() -> void:
	DebugLog.set_enabled(Settings.get_bool(SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	get_tree().set_auto_accept_quit(false)
	_store = DocumentStore.new()
	_apply_theme()
	_build_ui()
	_wire()
	_setup_intel()
	_restore_last_project()
	_restore_session()
	_start_session_autosave()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_session()
		get_tree().quit()

# --- Construction -----------------------------------------------------------

func _apply_theme() -> void:
	var font_size := Settings.get_int(SettingsKeys.SECTION_EDITOR, SettingsKeys.FONT_SIZE, DEFAULT_FONT_SIZE)
	theme = ThemeProvider.build_theme(font_size)

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = ThemeProvider.BG
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override(&"separation", 0)
	add_child(root_vbox)

	root_vbox.add_child(_build_toolbar())

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 220
	root_vbox.add_child(split)

	_file_tree = ProjectFileTree.new()
	_file_tree.custom_minimum_size = Vector2(180, 0)
	split.add_child(_file_tree)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override(&"separation", 0)
	split.add_child(right_vbox)

	_tab_strip = TabStrip.new()
	right_vbox.add_child(_tab_strip)

	_editor_host = Control.new()
	_editor_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_editor_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(_editor_host)

	_status_bar = StatusBar.new()
	root_vbox.add_child(_status_bar)

	_open_file_dialog = _make_file_dialog(FileDialog.FILE_MODE_OPEN_FILE)
	_open_file_dialog.filters = PackedStringArray(["*.gd ; GDScript"])
	add_child(_open_file_dialog)

	_open_folder_dialog = _make_file_dialog(FileDialog.FILE_MODE_OPEN_DIR)
	add_child(_open_folder_dialog)

func _build_toolbar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_child(_make_button("Open Folder", func() -> void: _open_folder_dialog.popup_centered(Vector2i(900, 600))))
	bar.add_child(_make_button("Open File", func() -> void: _open_file_dialog.popup_centered(Vector2i(900, 600))))
	bar.add_child(_make_button("Save", _save_active))
	return bar

func _make_button(label: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button

func _make_file_dialog(mode: FileDialog.FileMode) -> FileDialog:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.use_native_dialog = false
	return dialog

# --- Wiring -----------------------------------------------------------------

func _wire() -> void:
	_store.document_opened.connect(_on_document_opened)
	_store.document_closed.connect(_on_document_closed)
	_store.active_document_changed.connect(_on_active_changed)
	_store.document_modified.connect(_tab_strip.update_modified)

	_tab_strip.tab_activated.connect(_store.set_active)
	_tab_strip.tab_close_requested.connect(_on_tab_close_requested)

	_file_tree.file_activated.connect(_open_path)
	_open_file_dialog.file_selected.connect(_open_path)
	_open_folder_dialog.dir_selected.connect(_on_folder_selected)

func _setup_intel() -> void:
	_engine = CompletionEngine.new()
	_engine.set_text_provider(_provide_document_text)
	_engine.set_project(DEFAULT_PROJECT_DIR)
	_completion = CompletionController.new(_engine)
	_status_bar.set_intel_ready(true)
	_verify()

func _verify() -> void:
	print("[enum-assign] '", _engine.enum_assignment_type("extends Node\nvar x: GE.DIRECTION = ", 1, 99), "' (expect GE.DIRECTION)")
	print("[non-enum] '", _engine.enum_assignment_type("extends Node\nvar y: int = ", 1, 99), "' (expect empty)")
	await get_tree().create_timer(0.8).timeout
	_open_path(DEFAULT_PROJECT_DIR + "/scripts/creature.gd")
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png("C:/Users/User/Documents/Godot/godot-ide/_verify.png")
	var view := _active_view
	view.text = "extends Node\nfunc myfunc"
	view.set_caret_line(1)
	view.set_caret_column(view.get_line(1).length())
	view.insert_text_at_caret(" ")
	await get_tree().process_frame
	print("[func-paren] line='", view.get_line(1), "' caret=", view.get_caret_column(), " (expect func myfunc() caret=10)")

## Lets the completion engine read live (unsaved) text from open tabs; "" means
## the file is not open, so the engine falls back to disk.
func _provide_document_text(path: String) -> String:
	var doc := _store.get_document(path)
	return doc.text if doc != null else ""

# --- Store reactions --------------------------------------------------------

func _on_document_opened(doc: EditorDocument) -> void:
	_engine.refresh_file(doc.path, doc.text)
	var view := _create_view(doc)
	_views[doc.path] = view
	_tab_strip.add_document(doc)
	_save_session()

func _on_document_closed(path: String) -> void:
	_tab_strip.remove_document(path)
	if _views.has(path):
		var view: CodeEditorView = _views[path]
		if view == _active_view:
			_active_view = null
		view.queue_free()
		_views.erase(path)
	_carets.erase(path)
	_save_session()

func _on_active_changed(doc: EditorDocument) -> void:
	if _active_view != null:
		_active_view.visible = false
	if _views.has(doc.path):
		var view: CodeEditorView = _views[doc.path]
		view.visible = true
		view.queue_redraw()
		view.grab_focus()
		_active_view = view
		_status_bar.set_caret_position(view.get_caret_line(), view.get_caret_column())
	_tab_strip.set_active(doc.path)
	_save_session()

func _create_view(doc: EditorDocument) -> CodeEditorView:
	var view := CodeEditorView.new()
	# `_on_active_changed` hides whichever view is not active; the active one stays
	# visible. The view fills the host via set_anchors_and_offsets_preset in _configure.
	_editor_host.add_child(view)
	var highlighter := GdScriptHighlighterFactory.create(doc.text, _engine.project_class_names())
	view.bind_document(doc, highlighter, _tab_size())
	view.text_edited.connect(_tab_strip.update_modified)
	view.caret_moved.connect(_on_view_caret_moved)
	view.completion_requested.connect(_completion.on_completion_requested.bind(view))
	return view

func _on_view_caret_moved(doc: EditorDocument, line: int, column: int) -> void:
	_status_bar.set_caret_position(line, column)
	_carets[doc.path] = Vector2i(line, column)

# --- Commands ---------------------------------------------------------------

func _on_tab_close_requested(path: String) -> void:
	_store.close(path)

func _on_folder_selected(dir: String) -> void:
	_file_tree.set_root(dir)
	_engine.set_project(dir)
	Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.LAST_PROJECT_DIR, dir)

func _open_path(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("EditorShell: cannot open %s" % path)
		return
	var content := file.get_as_text()
	file.close()
	_store.open(path, content)

func _save_active() -> void:
	if _active_view == null or _active_view.document == null:
		return
	var doc := _active_view.document
	var file := FileAccess.open(doc.path, FileAccess.WRITE)
	if file == null:
		push_warning("EditorShell: cannot save %s" % doc.path)
		return
	file.store_string(doc.text)
	file.close()
	_store.mark_saved(doc.path)
	_engine.refresh_file(doc.path, doc.text)
	# Refresh highlighting so newly added enums/consts/classes get colored.
	_active_view.syntax_highlighter = GdScriptHighlighterFactory.create(doc.text, _engine.project_class_names())

func _restore_last_project() -> void:
	# Always open the default project on startup (per project decision).
	if DirAccess.dir_exists_absolute(DEFAULT_PROJECT_DIR):
		_file_tree.set_root(DEFAULT_PROJECT_DIR)
		Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.LAST_PROJECT_DIR, DEFAULT_PROJECT_DIR)

# --- Session persistence ----------------------------------------------------

## Reopens the tabs/files and caret positions from the previous session.
func _restore_session() -> void:
	_session.load_session()
	_restoring = true
	for path in _session.open_files():
		if FileAccess.file_exists(path):
			_open_path(path)
			var caret := _session.caret_of(path)
			var view: CodeEditorView = _views.get(path)
			if view != null:
				view.set_caret_line(caret.x)
				view.set_caret_column(caret.y)
				_carets[path] = caret
	_restoring = false
	var active := _session.active_file()
	if _views.has(active):
		_store.set_active(active)

func _save_session() -> void:
	if _restoring:
		return
	var open_paths := PackedStringArray()
	for path in _views:
		open_paths.append(path)
	var active := _active_view.document.path if _active_view != null and _active_view.document != null else ""
	var carets: Dictionary = {}
	for path in _carets:
		carets[path] = _carets[path]
	_session.save(open_paths, active, carets)

func _start_session_autosave() -> void:
	var timer := Timer.new()
	timer.wait_time = 4.0
	timer.autostart = true
	timer.timeout.connect(_save_session)
	add_child(timer)

# --- Shortcuts --------------------------------------------------------------

func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or not key.ctrl_pressed:
		return
	match key.keycode:
		KEY_S:
			_save_active()
			get_viewport().set_input_as_handled()
		KEY_W:
			_close_active()
			get_viewport().set_input_as_handled()

func _close_active() -> void:
	if _active_view != null and _active_view.document != null:
		_store.close(_active_view.document.path)

func _tab_size() -> int:
	return Settings.get_int(SettingsKeys.SECTION_EDITOR, SettingsKeys.TAB_SIZE, DEFAULT_TAB_SIZE)
