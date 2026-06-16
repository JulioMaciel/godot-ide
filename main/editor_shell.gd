extends Control
## Top-level coordinator: composes panels and wires signals between the document
## store, the UI components and (later) the LSP feature controllers. Intentionally
## thin — it holds no editing/business logic of its own (SRP).

const DEFAULT_FONT_SIZE := 15
const DEFAULT_TAB_SIZE := 4
const DEFAULT_PROJECT_DIR := "C:/Users/User/Documents/Godot/stronghold"
static var _CARET_MARK := char(0xFFFF)  # transient caret sentinel for line re-spacing

var _store: DocumentStore
var _tab_strip: TabStrip
var _file_tree: ProjectFileTree
var _status_bar: StatusBar
var _editor_host: Control
var _dock_host: Control                 # holds the editor host + the docs overlay (overlay/dock)
var _docs_overlay: DocsOverlay
var _docs_mode: DocsOverlay.Dock = DocsOverlay.Dock.OVERLAY
var _open_file_dialog: FileDialog
var _open_folder_dialog: FileDialog

var _views: Dictionary[String, CodeEditorView] = {}
var _active_view: CodeEditorView = null
var _preview_path: String = ""  # the single reusable "preview" tab (left-click), or ""

var _engine: CompletionEngine
var _completion: CompletionController
var _auto_type: AutoTypeController
var _auto_save: AutoSaveController
var _auto_format: AutoFormatController
var _trait: TraitController
var _checker: GdScriptChecker
var _diagnostics: DiagnosticsController
var _problems_panel: ProblemsPanel
var _quick_fix_menu: QuickFixMenu
var _quick_fix_options: Array[QuickFixOption] = []
var _scan_runner: ProjectDiagnosticsRunner

var _shortcuts: ShortcutRegistry
var _settings_panel: SettingsPanel
var _find_bar: FindBar
var _find: FindController
var _search_panel: SearchPanel
var _search: SearchController
var _rename_dialog: RenameDialog
var _rename_old: String = ""
var _rename_project: bool = false

var _session := SessionStore.new()
var _carets: Dictionary[String, Vector2i] = {}
var _restoring: bool = false

func _ready() -> void:
	DebugLog.set_enabled(Settings.get_bool(SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	get_tree().set_auto_accept_quit(false)
	_store = DocumentStore.new()
	_apply_theme()
	_build_ui()
	_setup_shortcuts()
	_wire()
	_setup_intel()
	_setup_autosave()
	_setup_autoformat()
	_setup_find()
	_setup_search()
	_setup_traits()
	_setup_diagnostics()
	_restore_last_project()
	_restore_session()
	_start_session_autosave()
	Settings.settings_changed.connect(_on_setting_changed)

func _setup_shortcuts() -> void:
	_shortcuts = ShortcutRegistry.new()
	_settings_panel = SettingsPanel.new()
	add_child(_settings_panel)
	_settings_panel.setup(_shortcuts)
	_rename_dialog = RenameDialog.new()
	add_child(_rename_dialog)
	_rename_dialog.rename_confirmed.connect(_on_rename_confirmed)

func _setup_autosave() -> void:
	_auto_save = AutoSaveController.new()
	add_child(_auto_save)
	_auto_save.save_due.connect(_autosave_modified)

func _setup_autoformat() -> void:
	_auto_format = AutoFormatController.new()
	add_child(_auto_format)
	_auto_format.format_due.connect(_format_active_line)

func _setup_find() -> void:
	_find = FindController.new()
	add_child(_find)
	_find.setup(_find_bar, func() -> CodeEditorView: return _active_view)

func _setup_search() -> void:
	_search = SearchController.new()
	add_child(_search)
	_search.setup(_search_panel, _file_tree.root_dir, _provide_document_text)
	_search.open_requested.connect(_focus_location)

func _setup_traits() -> void:
	_trait = TraitController.new()
	add_child(_trait)
	_trait.setup(_provide_document_text, _project_gd_files, _file_text, _apply_trait_open, _write_and_refresh)
	_trait.build(DEFAULT_PROJECT_DIR)

func _project_gd_files() -> PackedStringArray:
	return ProjectFiles.gd_files(_file_tree.root_dir())

## Applies a trait-synced rewrite to an OPEN tab (keeps caret, persists). Returns false when
## the file isn't open, so the controller writes it to disk instead.
func _apply_trait_open(path: String, text: String) -> bool:
	if not _views.has(path):
		return false
	var view: CodeEditorView = _views[path]
	view.set_document_text(text, view.get_caret_line(), view.get_caret_column())
	_persist(view.document)
	return true

func _write_and_refresh(path: String, text: String) -> void:
	_write_file(path, text)
	_engine.refresh_file(path, text)

func _setup_diagnostics() -> void:
	_checker = GdScriptChecker.new()
	add_child(_checker)
	_checker.setup(_diag_exe, _file_tree.root_dir)
	_diagnostics = DiagnosticsController.new()
	add_child(_diagnostics)
	_diagnostics.setup(_checker)
	_diagnostics.file_diagnostics_changed.connect(_on_file_diagnostics)
	_diagnostics.totals_changed.connect(_status_bar.set_problem_count)
	_problems_panel.problem_activated.connect(_focus_location)
	_problems_panel.close_requested.connect(_problems_panel.close)
	_quick_fix_menu = QuickFixMenu.new()
	add_child(_quick_fix_menu)
	_quick_fix_menu.chosen.connect(_on_quick_fix_chosen)
	_scan_runner = ProjectDiagnosticsRunner.new()
	add_child(_scan_runner)
	_scan_runner.setup(_project_gd_files, _file_text, _checker, _diagnostics)
	_scan_runner.progress.connect(_status_bar.set_scan_progress)
	_scan_runner.finished.connect(_on_scan_finished)

## The Godot binary used for `--check-only`. Defaults to this app's own executable (the
## editor exe during development); overridable via settings for a packaged build.
func _diag_exe() -> String:
	var configured := Settings.get_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_EXE, "")
	return configured if not configured.is_empty() else OS.get_executable_path()

## A file's diagnostics changed: repaint its open view's inline marks and rebuild the panel.
func _on_file_diagnostics(path: String, diagnostics: Array[Diagnostic]) -> void:
	if _views.has(path):
		_views[path].apply_diagnostics(diagnostics)
	_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
	if not diagnostics.is_empty():
		_problems_panel.open()

## Re-spaces the active line after typing settles. A marker tracks the caret across the
## rewrite (SpacingFormatter only adds/removes spaces, so the marker survives positionally).
func _format_active_line() -> void:
	if _active_view == null:
		return
	var line := _active_view.get_caret_line()
	var col := _active_view.get_caret_column()
	var original := _active_view.get_line(line)
	if col < 0 or col > original.length():
		return
	var marked := original.substr(0, col) + _CARET_MARK + original.substr(col)
	var formatted := SpacingFormatter.format(marked)
	var clean := formatted.replace(_CARET_MARK, "")
	if clean == original:
		return
	var new_col := formatted.find(_CARET_MARK)
	_active_view.apply_formatted_line(line, clean, new_col if new_col >= 0 else col)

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

	# Docked find bar (hidden until Ctrl+F); the VBox sizes it to its content.
	_find_bar = FindBar.new()
	right_vbox.add_child(_find_bar)

	# The editor area and the docs overlay share a dock host: the docs panel overlays the editor or
	# docks beside/below it (see _apply_docs_layout). Views are still added to _editor_host.
	_dock_host = Control.new()
	_dock_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dock_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(_dock_host)

	_editor_host = Control.new()
	_dock_host.add_child(_editor_host)

	_docs_overlay = DocsOverlay.new()
	_dock_host.add_child(_docs_overlay)  # added after the editor host → drawn on top in overlay mode
	_docs_overlay.dock_requested.connect(_on_docs_dock)
	_docs_overlay.close_requested.connect(_hide_docs)
	_apply_docs_layout()

	# Project-search results, docked at the bottom (hidden until Ctrl+Shift+F).
	_search_panel = SearchPanel.new()
	root_vbox.add_child(_search_panel)

	# Problems list, docked at the bottom (auto-shows when diagnostics exist; Ctrl+Shift+M).
	_problems_panel = ProblemsPanel.new()
	root_vbox.add_child(_problems_panel)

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
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_make_button("Settings", _open_settings))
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

	_file_tree.file_requested.connect(_on_file_requested)
	_open_file_dialog.file_selected.connect(_open_path)
	_open_folder_dialog.dir_selected.connect(_on_folder_selected)

func _setup_intel() -> void:
	_engine = CompletionEngine.new()
	_engine.set_text_provider(_provide_document_text)
	_engine.hide_private_members = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.HIDE_PRIVATE_MEMBERS, true)
	_engine.set_project(DEFAULT_PROJECT_DIR)
	_completion = CompletionController.new(_engine)
	_auto_type = AutoTypeController.new(_engine)
	_status_bar.set_intel_ready(true)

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
	if path == _preview_path:
		_preview_path = ""
	_carets.erase(path)
	if _diagnostics != null:
		_diagnostics.clear_file(path)
		_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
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
	# Check the focused file for errors + lint warnings (once on focus — not on bulk restore).
	if _diagnostics != null and not _restoring:
		_diagnostics.check(doc.path)
		_diagnostics.request_lint(doc.path, doc.text)
	_save_session()

func _create_view(doc: EditorDocument) -> CodeEditorView:
	var view := CodeEditorView.new()
	# `_on_active_changed` hides whichever view is not active; the active one stays
	# visible. The view fills the host via set_anchors_and_offsets_preset in _configure.
	_editor_host.add_child(view)
	var highlighter := GdScriptHighlighterFactory.create(doc.text, _engine.project_class_names())
	view.bind_document(doc, highlighter, _tab_size())
	view.text_edited.connect(_tab_strip.update_modified)
	view.text_edited.connect(_on_view_edited)
	view.caret_moved.connect(_on_view_caret_moved)
	view.completion_requested.connect(_completion.on_completion_requested.bind(view))
	view.line_left.connect(_auto_type.on_line_left)
	view.text_edited.connect(_auto_save.request)
	view.text_edited.connect(_auto_format.request)
	view.trait_import_requested.connect(_trait.offer_imports)
	view.trait_expand_requested.connect(_trait.expand_import)
	view.set_trait_provider(_trait.trait_names)
	return view

func _on_view_caret_moved(doc: EditorDocument, line: int, column: int) -> void:
	_status_bar.set_caret_position(line, column)
	_carets[doc.path] = Vector2i(line, column)

func _on_view_edited(doc: EditorDocument) -> void:
	if doc.path == _preview_path:
		_preview_path = ""  # editing a preview tab promotes it to a permanent tab
	if _diagnostics != null:
		_diagnostics.request_lint(doc.path, doc.text)  # live yellow warnings (debounced)

# --- Commands ---------------------------------------------------------------

func _on_tab_close_requested(path: String) -> void:
	_store.close(path)

func _on_folder_selected(dir: String) -> void:
	_file_tree.set_root(dir)
	_engine.set_project(dir)
	if _trait != null:
		_trait.build(dir)
	Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.LAST_PROJECT_DIR, dir)

func _on_file_requested(path: String, mode: int) -> void:
	match mode:
		ProjectFileTree.Mode.PREVIEW:
			_open_preview(path)
		ProjectFileTree.Mode.NEW_TAB:
			_open_new_tab(path)
		ProjectFileTree.Mode.FOCUS_OR_OPEN:
			if _views.has(path):
				_store.set_active(path)
			else:
				_open_preview(path)

## Left-click: open in the single reusable preview tab (closing the previous preview).
func _open_preview(path: String) -> void:
	if _views.has(path):
		_store.set_active(path)
		return
	if not _preview_path.is_empty() and _views.has(_preview_path):
		_store.close(_preview_path)
	_open_path(path)
	_preview_path = path

## Middle-click / double-click: open as a permanent tab (promote if it was the preview).
func _open_new_tab(path: String) -> void:
	if path == _preview_path:
		_preview_path = ""
	if _views.has(path):
		_store.set_active(path)
	else:
		_open_path(path)

func _open_path(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("EditorShell: cannot open %s" % path)
		return
	var content := file.get_as_text()
	file.close()
	_store.open(path, content)

func _save_active() -> void:
	if _active_view != null and _active_view.document != null:
		_persist(_active_view.document)

func _autosave_modified() -> void:
	var count := 0
	for path in _views:
		var doc := _store.get_document(path)
		if doc != null and doc.is_modified:
			_persist(doc)
			count += 1
	if count > 0:
		DebugLog.line("[autosave] persisted %d doc(s)" % count)

func _persist(doc: EditorDocument) -> void:
	if not DocumentSaver.save_to_disk(doc):
		return
	_store.mark_saved(doc.path)
	_engine.refresh_file(doc.path, doc.text)
	# Refresh highlighting so newly added enums/consts/classes get colored.
	if _views.has(doc.path):
		_views[doc.path].syntax_highlighter = GdScriptHighlighterFactory.create(doc.text, _engine.project_class_names())
	# Re-sync trait mirrors project-wide when a trait-definition file changes.
	if _trait != null:
		_trait.on_file_saved(doc.path, doc.text)
	# Re-check the just-saved (now on-disk) file for compile errors.
	if _diagnostics != null:
		_diagnostics.check(doc.path)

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
	if not key.pressed or key.echo:
		return
	# Esc hides the docs panel when it's open (a fixed, non-rebindable behaviour).
	if key.keycode == KEY_ESCAPE and _docs_overlay.visible:
		_hide_docs()
		get_viewport().set_input_as_handled()
		return
	var action := _shortcuts.match_action(key)
	if action == &"":
		return
	_dispatch_shortcut(action)
	get_viewport().set_input_as_handled()

func _dispatch_shortcut(action: StringName) -> void:
	match action:
		ShortcutActions.SAVE:
			_save_active()
		ShortcutActions.CLOSE_TAB:
			_close_active()
		ShortcutActions.OPEN_FILE:
			_open_file_dialog.popup_centered(Vector2i(900, 600))
		ShortcutActions.OPEN_FOLDER:
			_open_folder_dialog.popup_centered(Vector2i(900, 600))
		ShortcutActions.OPEN_SETTINGS:
			_open_settings()
		ShortcutActions.FIND:
			_find.open()
		ShortcutActions.GO_TO_DEFINITION:
			_go_to_definition()
		ShortcutActions.FIND_IN_PROJECT:
			_search.open()
		ShortcutActions.RENAME:
			_rename_symbol()
		ShortcutActions.TOGGLE_PROBLEMS:
			_problems_panel.toggle()
		ShortcutActions.QUICK_FIX:
			_apply_quick_fix()
		ShortcutActions.SCAN_PROJECT:
			_scan_runner.start()
		ShortcutActions.TOGGLE_DOCS:
			_toggle_docs()

## Ctrl+.: the context action. Collects every fix available at the caret (lint auto-fixes for the
## line + match-case fill) and applies it directly when there's exactly one, or pops a menu when
## several apply (e.g. an untyped decl offers both ':=' and an explicit type).
func _apply_quick_fix() -> void:
	if _active_view == null:
		return
	var options := _collect_quick_fixes(_active_view.get_caret_line())
	if options.is_empty():
		DebugLog.line("[quickfix] nothing applicable")
		return
	if options.size() == 1:
		options[0].apply.call()
		return
	_show_quick_fix_menu(options)

## Every Quick Fix option applicable at `line`, in priority order. Each option's Callable performs
## its edit when invoked (directly or from the menu).
func _collect_quick_fixes(line: int) -> Array[QuickFixOption]:
	var options: Array[QuickFixOption] = []
	var src := _active_view.get_line(line)
	var signal_fix := QuickFix.signal_fix(src)
	if not signal_fix.is_empty():
		options.append(_line_fix(line, "Reference the signal directly", signal_fix))
	var sname_fix := QuickFix.stringname_fix(src)
	if not sname_fix.is_empty():
		options.append(_line_fix(line, "Convert to StringName (&\"…\")", sname_fix))
	var infer_fix := QuickFix.to_inferred_assign(src)
	if not infer_fix.is_empty():
		options.append(_line_fix(line, "Use ':=' inference", infer_fix))
	var typed_fix := _engine.rewrite_untyped_declaration(_active_view.text, src)
	if not typed_fix.is_empty():
		options.append(_line_fix(line, "Add explicit type", typed_fix))
	var header := _engine.match_header_line(_active_view.text, line)
	if header >= 0 and not _engine.match_case_values(_active_view.text, header).is_empty():
		options.append(QuickFixOption.new("Fill missing match cases", _fill_match_cases.bind(line)))
	return options

## Wraps a whole-line rewrite as a menu option (reads captured values only — safe lambda capture).
func _line_fix(line: int, label: String, new_text: String) -> QuickFixOption:
	return QuickFixOption.new(label, func() -> void:
		_active_view.apply_quick_fix(line, new_text)
		DebugLog.line("[quickfix] %s (line %d)" % [label, line]))

func _show_quick_fix_menu(options: Array[QuickFixOption]) -> void:
	_quick_fix_options = options
	var labels := PackedStringArray()
	for option in options:
		labels.append(option.label)
	var caret: Vector2 = _active_view.get_global_transform() * _active_view.get_caret_draw_pos()
	_quick_fix_menu.show_options(labels, Vector2i(caret) + Vector2i(0, int(_active_view.get_line_height())))

func _on_quick_fix_chosen(index: int) -> void:
	if index >= 0 and index < _quick_fix_options.size():
		_quick_fix_options[index].apply.call()

## Ctrl+Shift+B finished (or was cancelled): clear the progress label and surface the results panel
## (opens even when clean so the user gets explicit "No problems" feedback).
func _on_scan_finished() -> void:
	_status_bar.set_scan_progress(0, 0)
	_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
	_problems_panel.open()

# --- Docs overlay (Alt+Home / Esc) ------------------------------------------

const _DOCS_DOCK_RATIO := 0.5

func _toggle_docs() -> void:
	if _docs_overlay.visible:
		_hide_docs()
	else:
		_show_docs()

func _show_docs() -> void:
	_docs_overlay.visible = true
	_apply_docs_layout()

func _hide_docs() -> void:
	_docs_overlay.visible = false
	_apply_docs_layout()

## A header dock button was pressed: re-place the panel (showing it if it was hidden).
func _on_docs_dock(mode: DocsOverlay.Dock) -> void:
	_docs_mode = mode
	_docs_overlay.visible = true
	_apply_docs_layout()

## Lays out the editor host and the docs panel within the shared dock host. Hidden → editor fills;
## overlay → docs covers the editor; right/down → editor shrinks and the panel takes the freed side.
func _apply_docs_layout() -> void:
	if _editor_host == null or _docs_overlay == null:
		return
	if not _docs_overlay.visible:
		_set_anchors(_editor_host, 0.0, 0.0, 1.0, 1.0)
		return
	match _docs_mode:
		DocsOverlay.Dock.RIGHT:
			_set_anchors(_editor_host, 0.0, 0.0, _DOCS_DOCK_RATIO, 1.0)
			_set_anchors(_docs_overlay, _DOCS_DOCK_RATIO, 0.0, 1.0, 1.0)
		DocsOverlay.Dock.DOWN:
			_set_anchors(_editor_host, 0.0, 0.0, 1.0, _DOCS_DOCK_RATIO)
			_set_anchors(_docs_overlay, 0.0, _DOCS_DOCK_RATIO, 1.0, 1.0)
		_:  # OVERLAY
			_set_anchors(_editor_host, 0.0, 0.0, 1.0, 1.0)
			_set_anchors(_docs_overlay, 0.0, 0.0, 1.0, 1.0)

## Anchors a child to a fractional rect of its parent with zero offsets (a code-built Control needs
## both anchors AND offsets set, or it stays 0×0 — see CLAUDE.md gotcha).
func _set_anchors(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0

## Generates `pass`-bodied case branches for every enum value missing from the match block at/around
## the caret (does nothing when not in a match-on-enum block or all cases are present).
func _fill_match_cases(caret_line: int) -> void:
	var header := _engine.match_header_line(_active_view.text, caret_line)
	if header < 0:
		return
	var values := _engine.match_case_values(_active_view.text, header)
	if values.is_empty():
		return
	var result := MatchFill.fill(_active_view.text, header, values)
	if result.is_empty():
		return
	var new_text: String = result.text
	var new_caret: int = result.caret_line
	_active_view.set_document_text(new_text, new_caret, 0)
	DebugLog.line("[match-fill] header %d, %d value(s)" % [header, values.size()])

func _open_settings() -> void:
	_settings_panel.popup_centered(Vector2i(480, 560))

## F12: jump to the declaration of the symbol under the caret (opens its file if needed).
func _go_to_definition() -> void:
	if _active_view == null or _active_view.document == null:
		return
	var loc := _engine.locate_definition(_active_view.text, _active_view.document.path,
		_active_view.get_caret_line(), _active_view.get_caret_column())
	if loc.is_empty():
		DebugLog.line("[go-to] no definition under caret")
		return
	_focus_location(loc.path, loc.line)

## F2: rename the symbol under the caret. A project `class_name` (global, unique) renames
## across all files; anything else renames within the current file only (avoids clobbering
## same-named members in unrelated classes — a full semantic rename needs a real parser).
func _rename_symbol() -> void:
	if _active_view == null or _active_view.document == null:
		return
	var symbol := _engine.symbol_at(_active_view.text, _active_view.get_caret_line(), _active_view.get_caret_column())
	if symbol.is_empty():
		return
	_rename_old = symbol
	_rename_project = _engine.is_project_class(symbol)
	var scope := "Renames '%s' across the project (class)." % symbol if _rename_project \
		else "Renames '%s' in this file." % symbol
	_rename_dialog.open(symbol, scope)

func _on_rename_confirmed(new_name: String) -> void:
	if _rename_project:
		var changed := _apply_project_rename(_rename_old, new_name)
		DebugLog.line("[rename] '%s' -> '%s' across %d file(s)" % [_rename_old, new_name, changed])
	elif _active_view != null:
		var renamed := TextSearch.replace_all(_active_view.text, _rename_old, new_name, true, true)
		_active_view.set_document_text(renamed, _active_view.get_caret_line(), _active_view.get_caret_column())

## Whole-word, case-sensitive rename of `old` -> `new` across every project .gd file.
## Open files update their buffer + persist; closed files are written + re-indexed.
func _apply_project_rename(old: String, new_name: String) -> int:
	var root := _file_tree.root_dir()
	if root.is_empty():
		return 0
	var changed := 0
	for path in ProjectFiles.gd_files(root):
		var text := _file_text(path)
		var renamed := TextSearch.replace_all(text, old, new_name, true, true)
		if renamed == text:
			continue
		changed += 1
		if _views.has(path):
			var view: CodeEditorView = _views[path]
			view.set_document_text(renamed, view.get_caret_line(), view.get_caret_column())
			_persist(view.document)
		else:
			_write_file(path, renamed)
			_engine.refresh_file(path, renamed)
	return changed

func _file_text(path: String) -> String:
	var live := _provide_document_text(path)
	if not live.is_empty():
		return live
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text

func _write_file(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()

## Opens (or focuses) `path` and places the caret at `line` (used by F12 + project search).
func _focus_location(path: String, line: int) -> void:
	if not _views.has(path):
		_open_new_tab(path)
	elif _active_view == null or _active_view.document == null or _active_view.document.path != path:
		_store.set_active(path)
	var view: CodeEditorView = _views.get(path)
	if view != null:
		view.set_caret_line(clampi(line, 0, maxi(0, view.get_line_count() - 1)))
		view.set_caret_column(0)
		view.center_viewport_to_caret()
		view.grab_focus()
		DebugLog.line("[focus] %s:%d" % [path, line])

## Applies the settings that affect already-built UI live (toggles read on demand
## elsewhere need no action here).
func _on_setting_changed(section: StringName, key: StringName) -> void:
	if section == SettingsKeys.SECTION_DEBUG and key == SettingsKeys.LOG_ENABLED:
		DebugLog.set_enabled(Settings.get_bool(SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.FONT_SIZE:
		_apply_theme()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.TAB_SIZE:
		var new_tab_size := _tab_size()
		for path in _views:
			_views[path].indent_size = new_tab_size
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.HIDE_PRIVATE_MEMBERS:
		_engine.hide_private_members = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.HIDE_PRIVATE_MEMBERS, true)
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.DIAGNOSTICS_ENABLED:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, true):
			if _active_view != null and _active_view.document != null:
				_diagnostics.check(_active_view.document.path)
		else:
			_diagnostics.clear_compiler()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.LINT_WARNINGS:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.LINT_WARNINGS, true):
			if _active_view != null and _active_view.document != null:
				_diagnostics.request_lint(_active_view.document.path, _active_view.document.text)
		else:
			_diagnostics.clear_lints()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.TRAITS_ENABLED:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.TRAITS_ENABLED, true):
			if _active_view != null and _active_view.document != null:
				_diagnostics.request_lint(_active_view.document.path, _active_view.document.text)
		else:
			_diagnostics.clear_traits()

func _close_active() -> void:
	if _active_view != null and _active_view.document != null:
		_store.close(_active_view.document.path)

func _tab_size() -> int:
	return Settings.get_int(SettingsKeys.SECTION_EDITOR, SettingsKeys.TAB_SIZE, DEFAULT_TAB_SIZE)
