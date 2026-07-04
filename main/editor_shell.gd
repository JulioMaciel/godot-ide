extends Control
## Top-level coordinator: composes panels and wires signals between the document
## store, the UI components and (later) the LSP feature controllers. Intentionally
## thin — it holds no editing/business logic of its own (SRP).

const DEFAULT_FONT_SIZE := 15
const DEFAULT_TAB_SIZE := 4
const DEFAULT_PROJECT_DIR := "C:/Users/User/Documents/Godot/stronghold"
## Synthetic path scheme for read-only engine-documentation tabs (`godot-doc://Sprite2D`). Such tabs
## are not files: they skip indexing, diagnostics, auto-save and session persistence.
const DOC_SCHEME := "godot-doc://"
## Synthetic path for the single Settings tab. Trailing segment doubles as the tab title
## (EditorDocument.display_name() -> "Settings"), so no TabStrip special-casing is needed.
const SETTINGS_PATH := "godot-settings://Settings"
static var _CARET_MARK := char(0xFFFF)  # transient caret sentinel for line re-spacing

var _tree: EditorGroupTree              # the split layout (N nestable editor groups)
var _active_group: EditorGroup          # the focused editor group; `.active_view` = the focused view
var _context_group: EditorGroup         # the group whose tab menu is currently open
var _tab_menu: TabContextMenu
var _icon_dialog: IconPickerDialog       # the per-file emoji-icon picker (opened from the tab menu)
var _pending_icon_path: String = ""      # the path the icon picker is currently editing
var _file_tree: ProjectFileTree
var _main_split: HSplitContainer        # left (file panel) | right (editor); autosize sets its offset
var _file_menu: FileContextMenu
var _file_name_dialog: FileNameDialog
var _delete_dialog: ConfirmationDialog
var _pending_file_path: String = ""
var _pending_file_action: FileContextMenu.Action = FileContextMenu.Action.OPEN
var _status_bar: StatusBar
var _dock_host: Control                 # holds the editor group(s) + the docs overlay (overlay/dock)
var _docs_overlay: DocsOverlay
var _docs_mode: DocsOverlay.Dock = DocsOverlay.Dock.OVERLAY
var _strenum_panel: StrenumPanel       # dedicated dock for strenum files (one editable tab each)
var _strenum_group: EditorGroup        # the panel's editor group (not part of the split tree)
var _open_file_dialog: FileDialog
var _open_folder_dialog: FileDialog
var _show_hidden_button: Button

var _engine: CompletionEngine
var _completion: CompletionController
var _signature_help: SignatureHelp
var _auto_type: AutoTypeController
var _auto_save: AutoSaveController
var _auto_format: AutoFormatController
var _trait: TraitController
var _checker: GdScriptChecker
var _diagnostics: DiagnosticsController
var _problems_panel: ProblemsPanel
var _problems_auto: bool = false        # the panel is open because diagnostics auto-opened it
var _quick_fix_menu: QuickFixMenu
var _quick_fix_options: Array[QuickFixOption] = []
var _scan_runner: ProjectDiagnosticsRunner
var _editor_menu: EditorContextMenu
var _return_type_menu: ReturnTypeMenu
var _return_type_list_dialog: ReturnTypeListDialog
var _color_dialog: ColorPickerDialog
var _pending_color_id: StringName = &""
var _folder_color_dialog: ColorPickerDialog
var _pending_folder_color_path: String = ""

var _shortcuts: ShortcutRegistry
var _find_bar: FindBar
var _find: FindController
var _search_panel: SearchPanel
var _search: SearchController
var _rename_dialog: RenameDialog
var _rename_old: String = ""
var _rename_project: bool = false

var _session := SessionStore.new()
var _carets: Dictionary[String, Vector2i] = {}
var _closed_tabs := ClosedTabsHistory.new()
var _nav := NavigationTracker.new()
var _restoring: bool = false
# Timestamp of the last lone-Ctrl tap, for the double-tap-Ctrl comment gesture (0 = no pending tap).
var _last_ctrl_tap_ms: int = 0
const _DOUBLE_CTRL_WINDOW_MS := 400
# Paths with edits not yet validated. Diagnostics run when the user settles (leaves the line
# or the view blurs) — never mid-typing — so this marks which docs need a pass at that point.
var _unvalidated: Dictionary[String, bool] = {}

func _ready() -> void:
	DebugLog.set_enabled(Settings.get_bool(SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	get_tree().set_auto_accept_quit(false)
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
	_setup_strenum_panel()
	_restore_last_project()
	_restore_session()
	_start_session_autosave()
	Settings.settings_changed.connect(_on_setting_changed)

func _setup_shortcuts() -> void:
	_shortcuts = ShortcutRegistry.new()
	_return_type_list_dialog = ReturnTypeListDialog.new()
	add_child(_return_type_list_dialog)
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
	_find.setup(_find_bar, func() -> CodeEditorView: return _active_group.active_view)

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
	var view := _view_anywhere(path)
	if view == null:
		return false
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
	_diagnostics.set_strenum_engine(_engine)  # _setup_intel() ran first, so _engine exists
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

## A file's diagnostics changed: repaint its open view's inline marks and rebuild the panel. The
## panel auto-opens when problems appear and auto-hides once they're all cleared — but only if it
## was auto-opened (a manual open via Ctrl+Shift+M / a scan keeps it visible; see `_problems_auto`).
func _on_file_diagnostics(path: String, diagnostics: Array[Diagnostic]) -> void:
	var view := _view_anywhere(path)
	if view != null:
		view.apply_diagnostics(diagnostics)
	_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
	if not _diagnostics.all_diagnostics().is_empty():
		if not _problems_panel.is_open():
			_problems_panel.open()
			_problems_auto = true
	elif _problems_auto:
		_problems_panel.close()
		_problems_auto = false

## Re-spaces the active line after typing settles. A marker tracks the caret across the
## rewrite (SpacingFormatter only adds/removes spaces, so the marker survives positionally).
func _format_active_line() -> void:
	if _active_group.active_view == null:
		return
	var line := _active_group.active_view.get_caret_line()
	var col := _active_group.active_view.get_caret_column()
	var original := _active_group.active_view.get_line(line)
	if col < 0 or col > original.length():
		return
	var marked := original.substr(0, col) + _CARET_MARK + original.substr(col)
	var formatted := SpacingFormatter.format(marked)
	var clean := formatted.replace(_CARET_MARK, "")
	if clean == original:
		return
	var new_col := formatted.find(_CARET_MARK)
	_active_group.active_view.apply_formatted_line(line, clean, new_col if new_col >= 0 else col)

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

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.split_offset = 220
	root_vbox.add_child(split)
	_main_split = split

	# Left column: the icon ribbon sits above the file tree (frees the old strip over the tabs).
	var left := VBoxContainer.new()
	left.add_theme_constant_override(&"separation", 0)
	split.add_child(left)
	left.add_child(_build_ribbon())

	_file_tree = ProjectFileTree.new()
	_file_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_file_tree.custom_minimum_size = Vector2(180, 0)
	_file_tree.set_class_color_resolver(_class_color_for_path)
	left.add_child(_file_tree)
	_file_tree.set_show_hidden(_show_hidden_button.button_pressed)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override(&"separation", 0)
	split.add_child(right_vbox)

	# Docked find bar (hidden until Ctrl+F); the VBox sizes it to its content.
	_find_bar = FindBar.new()
	right_vbox.add_child(_find_bar)

	# The editor group(s) and the docs overlay share a dock host: the docs panel overlays the group or
	# docks beside/below it (see _apply_docs_layout). Each group owns its tab strip + view host.
	_dock_host = Control.new()
	_dock_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dock_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(_dock_host)

	_tree = EditorGroupTree.new()
	add_child(_tree)
	_tree.group_created.connect(_register_group)
	_dock_host.add_child(_tree.holder())
	_active_group = _tree.create_root()

	_docs_overlay = DocsOverlay.new()
	_dock_host.add_child(_docs_overlay)  # added after the group tree → drawn on top in overlay mode
	_docs_overlay.dock_requested.connect(_on_docs_dock)
	_docs_overlay.close_requested.connect(_hide_docs)
	_apply_docs_layout()

	# Project-search results, docked at the bottom (hidden until Ctrl+Shift+F).
	_search_panel = SearchPanel.new()
	root_vbox.add_child(_search_panel)

	# Problems list, docked at the bottom (auto-shows when diagnostics exist; Ctrl+Shift+M).
	_problems_panel = ProblemsPanel.new()
	root_vbox.add_child(_problems_panel)

	# String-enum panel, docked at the bottom (hidden until Ctrl+Shift+E / a go-to-def reveal). Hosts a
	# dedicated editor group with one non-closable, reorderable tab per file under strenum/.
	_strenum_panel = StrenumPanel.new()
	root_vbox.add_child(_strenum_panel)
	_strenum_panel.close_requested.connect(_on_strenum_close)
	_strenum_group = EditorGroup.new()
	_strenum_panel.mount(_strenum_group)        # group enters the tree → its tab strip's _ready runs
	_register_strenum_group(_strenum_group)     # …so set_reorderable(true) here isn't reset by _ready

	_status_bar = StatusBar.new()
	root_vbox.add_child(_status_bar)

	_open_file_dialog = _make_file_dialog(FileDialog.FILE_MODE_OPEN_FILE)
	_open_file_dialog.filters = PackedStringArray(["*.gd ; GDScript"])
	add_child(_open_file_dialog)

	_open_folder_dialog = _make_file_dialog(FileDialog.FILE_MODE_OPEN_DIR)
	add_child(_open_folder_dialog)

## Minimal icon ribbon for the top of the file panel: Open Folder, Save, a show-hidden toggle,
## Settings (Open File is dropped — Ctrl+O still works). Glyph buttons (no runtime icon library),
## tooltips spell them out.
func _build_ribbon() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 2)
	bar.add_child(_make_icon_button("📁", "Open Folder", func() -> void: _open_folder_dialog.popup_centered(Vector2i(900, 600))))
	bar.add_child(_make_icon_button("💾", "Save", _save_active))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_show_hidden_button = _make_toggle_button("🙈", "Show hidden files/folders", _on_show_hidden_toggled)
	# set_pressed_no_signal: setting `button_pressed` directly would emit `toggled` synchronously,
	# which would fire before `_file_tree` exists (built right after the ribbon).
	_show_hidden_button.set_pressed_no_signal(Settings.get_bool(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.SHOW_HIDDEN_FILES, false))
	bar.add_child(_show_hidden_button)
	bar.add_child(_make_icon_button("⚙", "Settings", _open_settings))
	return bar

func _make_icon_button(glyph: String, tooltip: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = glyph
	button.tooltip_text = tooltip
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button

func _make_toggle_button(glyph: String, tooltip: String, on_toggled: Callable) -> Button:
	var button := Button.new()
	button.text = glyph
	button.tooltip_text = tooltip
	button.flat = true
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.toggled.connect(on_toggled)
	return button

## Ignores the hidden-paths filter entirely so every file/folder shows (dimmed if individually
## hidden) — the escape hatch for the per-item Hide action in the context menu.
func _on_show_hidden_toggled(pressed: bool) -> void:
	Settings.set_bool(SettingsKeys.SECTION_FILE_TREE, SettingsKeys.SHOW_HIDDEN_FILES, pressed)
	_file_tree.set_show_hidden(pressed)

func _make_file_dialog(mode: FileDialog.FileMode) -> FileDialog:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.use_native_dialog = false
	return dialog

# --- Wiring -----------------------------------------------------------------

func _wire() -> void:
	# Editor-group signals are wired per group via `_register_group` (driven by `_tree.group_created`,
	# including the root group built in `_build_ui`).
	_tab_menu = TabContextMenu.new()
	add_child(_tab_menu)
	_tab_menu.action_chosen.connect(_on_tab_action)
	_icon_dialog = IconPickerDialog.new()
	add_child(_icon_dialog)
	_icon_dialog.submitted.connect(_on_icon_submitted)
	_editor_menu = EditorContextMenu.new()
	add_child(_editor_menu)
	_editor_menu.bulk_chosen.connect(_on_bulk_color)
	_return_type_menu = ReturnTypeMenu.new()
	add_child(_return_type_menu)
	_color_dialog = ColorPickerDialog.new()
	add_child(_color_dialog)
	_color_dialog.picked.connect(_on_color_picked)
	_color_dialog.preview.connect(_on_color_preview)
	_color_dialog.cancelled.connect(_on_color_cancelled)
	_folder_color_dialog = ColorPickerDialog.new()
	add_child(_folder_color_dialog)
	_folder_color_dialog.picked.connect(_on_folder_color_picked)
	_folder_color_dialog.preview.connect(_on_folder_color_preview)
	_folder_color_dialog.cancelled.connect(_on_folder_color_cancelled)

	_file_tree.file_requested.connect(_on_file_requested)
	_file_tree.file_context_requested.connect(_on_file_context)
	_file_tree.file_move_requested.connect(_move_file)
	_file_tree.autosize_requested.connect(_on_tree_autosize)
	_file_menu = FileContextMenu.new()
	add_child(_file_menu)
	_file_menu.action_chosen.connect(_on_file_action)
	_file_name_dialog = FileNameDialog.new()
	add_child(_file_name_dialog)
	_file_name_dialog.submitted.connect(_on_file_name_submitted)
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "Delete File"
	add_child(_delete_dialog)
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_open_file_dialog.file_selected.connect(_open_path)
	_open_folder_dialog.dir_selected.connect(_on_folder_selected)

func _setup_intel() -> void:
	_engine = CompletionEngine.new()
	_engine.set_text_provider(_provide_document_text)
	_engine.hide_private_members = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.HIDE_PRIVATE_MEMBERS, true)
	_engine.offer_override_completions = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.OVERRIDE_COMPLETION, true)
	_engine.offer_postfix_completions = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.POSTFIX_COMPLETION, true)
	_engine.set_project(DEFAULT_PROJECT_DIR)
	_completion = CompletionController.new(_engine)
	_auto_type = AutoTypeController.new(_engine)
	_auto_type.rewrite_applied.connect(_on_auto_type_rewrite_applied)
	_signature_help = SignatureHelp.new()
	add_child(_signature_help)

## Lets the completion engine read live (unsaved) text from open tabs; "" means
## the file is not open, so the engine falls back to disk.
func _provide_document_text(path: String) -> String:
	var doc := _doc_anywhere(path)
	return doc.text if doc != null else ""

# --- Editor groups ----------------------------------------------------------

## Wires one editor group's store + tab signals to the shell handlers (each bound with the group, so
## handlers know which group fired). Called for every group the tree creates (root + splits).
func _register_group(group: EditorGroup) -> void:
	group.store.document_opened.connect(_on_document_opened.bind(group))
	group.store.document_closed.connect(_on_document_closed.bind(group))
	group.store.active_document_changed.connect(_on_active_changed.bind(group))
	group.store.document_modified.connect(group.tab_strip.update_modified)
	group.tab_strip.set_color_resolver(_tab_swatch_color_for_path)
	group.tab_strip.tab_activated.connect(_on_tab_activated.bind(group))
	group.tab_strip.tab_close_requested.connect(_on_tab_close_requested.bind(group))
	group.tab_strip.tab_context_requested.connect(_on_tab_context.bind(group))
	group.tab_dropped.connect(_on_tab_dropped)

## A view in `group` took keyboard focus (clicked into, or grab_focus on activation). Marks its group
## as active AND reports its location to the navigation tracker — so focusing a DIFFERENT split panel
## (which doesn't change that panel's active document, hence fires no active_document_changed) still
## counts as a navigation. Tab switches reach the tracker via _on_active_changed; this covers the
## click-into-another-panel case so Back/Forward spans panels, not just the primary one.
func _on_view_focus_entered(group: EditorGroup) -> void:
	# Focusing a strenum-panel editor must NOT make it the "active group" (which would retarget opens /
	# Ctrl+S to the panel). Editing still works — the view holds keyboard focus regardless.
	if group == _strenum_group:
		return
	_set_active_group(group)
	if group.active_view != null and group.active_view.document != null \
			and not _is_doc_path(group.active_view.document.path):
		var view := group.active_view
		_nav.note(view.document.path, Vector2i(view.get_caret_line(), view.get_caret_column()))

## Marks `group` as the focused group (its `active_view` is the globally focused view). Status bar
## follows; no grab_focus here (callers / focus_entered drive focus to avoid re-entrancy).
func _set_active_group(group: EditorGroup) -> void:
	if group == null:
		return
	_active_group = group
	if _signature_help != null:
		_signature_help.hide_help()  # a tab/group switch invalidates the hint's position + context
	if group.active_view != null:
		_status_bar.set_caret_position(group.active_view.get_caret_line(), group.active_view.get_caret_column())

# --- Cross-group lookups (one document lives in exactly one group) ----------

## The group holding `path` — a split-tree leaf, or the strenum panel's group. null when nowhere.
func _group_of(path: String) -> EditorGroup:
	var group := _tree.group_of(path)
	if group != null:
		return group
	if _strenum_group != null and _strenum_group.has(path):
		return _strenum_group
	return null

func _doc_anywhere(path: String) -> EditorDocument:
	var group := _group_of(path)
	return group.store.get_document(path) if group != null else null

func _view_anywhere(path: String) -> CodeEditorView:
	var group := _group_of(path)
	return group.views[path] if group != null and group.views.has(path) else null

## Focuses `path` in whichever group already holds it (no-op when not open anywhere).
func _focus_path(path: String) -> void:
	var group := _group_of(path)
	if group != null:
		group.store.set_active(path)

## Every open code view (split-tree groups + the strenum panel): highlighter rebuild / tab-size /
## autosave. Doc-page tabs (godot-doc://) are excluded — they aren't CodeEditorViews.
func _all_views() -> Array[CodeEditorView]:
	var out: Array[CodeEditorView] = []
	for group in _managed_groups():
		for path in group.views:
			out.append(group.views[path])
	return out

## All editor groups whose code views the shell manages for save/highlight/tab-size: the split-tree
## leaves plus the strenum panel's group (which lives outside the tree).
func _managed_groups() -> Array[EditorGroup]:
	var groups := _tree.groups()
	if _strenum_group != null:
		groups.append(_strenum_group)
	return groups

# --- Strenum panel ----------------------------------------------------------

## Wires the strenum panel's editor group: it reuses the normal view stack (full editing / completion /
## diagnostics via `_create_view`) but with strenum-specific open/active/close handlers — no close
## button, no split, no tab context menu. Tabs are reorderable and the new order is persisted.
func _register_strenum_group(group: EditorGroup) -> void:
	group.store.document_opened.connect(_on_strenum_opened.bind(group))
	group.store.document_closed.connect(_on_strenum_closed.bind(group))
	group.store.active_document_changed.connect(_on_strenum_active.bind(group))
	group.store.document_modified.connect(group.tab_strip.update_modified)
	group.tab_strip.set_color_resolver(_tab_swatch_color_for_path)
	group.tab_strip.tab_activated.connect(_on_tab_activated.bind(group))
	group.tab_strip.set_reorderable(true)
	group.tab_strip.tabs_reordered.connect(_on_strenum_reordered)

func _on_strenum_opened(doc: EditorDocument, group: EditorGroup) -> void:
	_engine.refresh_file(doc.path, doc.text)
	group.views[doc.path] = _create_view(doc, group)
	group.tab_strip.add_document(doc)

func _on_strenum_active(doc: EditorDocument, group: EditorGroup) -> void:
	if group.active_view != null:
		group.active_view.visible = false
		group.active_view = null
	if group.views.has(doc.path):
		var view: CodeEditorView = group.views[doc.path]
		view.visible = true
		view.queue_redraw()
		if not _restoring:  # don't steal focus from the main editor during startup populate
			view.grab_focus()
		group.active_view = view
	group.tab_strip.set_active(doc.path)
	if _diagnostics != null and not _restoring:
		_diagnostics.check(doc.path)
		_diagnostics.request_lint(doc.path, doc.text)

func _on_strenum_closed(path: String, group: EditorGroup) -> void:
	group.tab_strip.remove_document(path)
	if group.views.has(path):
		var view: CodeEditorView = group.views[path]
		if view == group.active_view:
			group.active_view = null
		view.queue_free()
		group.views.erase(path)
	_unvalidated.erase(path)

func _on_strenum_reordered(ordered: Array[String]) -> void:
	Settings.set_string_array(SettingsKeys.SECTION_EDITOR, SettingsKeys.STRENUM_TAB_ORDER, PackedStringArray(ordered))

## Opens every strenum file (strenum/*.gd) as a tab in the panel, honouring the saved order; files
## already open stay in place. Called once the project index is built and after a strenum is created.
func _populate_strenum_panel() -> void:
	if _strenum_group == null:
		return
	for path in _ordered_strenum_paths():
		if not _strenum_group.has(path):
			_strenum_group.store.open(path, _file_text(path))

## strenum/*.gd ordered by the persisted tab order (known paths first in saved order; new files
## appended in folder order). Drops saved entries no longer on disk.
func _ordered_strenum_paths() -> PackedStringArray:
	var available := _engine.strenum_paths()
	var out := PackedStringArray()
	for path in Settings.get_string_array(SettingsKeys.SECTION_EDITOR, SettingsKeys.STRENUM_TAB_ORDER, PackedStringArray()):
		if path in available:
			out.append(path)
	for path in available:
		if not (path in out):
			out.append(path)
	return out

## Reveals `path` in the strenum panel (opening its tab if needed) and shows + un-collapses the panel.
func _reveal_strenum(path: String) -> void:
	if _strenum_group == null:
		return
	_strenum_panel.open()
	_strenum_panel.set_collapsed(false)
	if not _strenum_group.has(path):
		_strenum_group.store.open(path, _file_text(path))
	else:
		_strenum_group.store.set_active(path)

## Enter on a `strenum Name: a, b` line: create strenum/<name>.gd (unless it already exists) from the
## sugar, index + highlight it, and reveal it in the panel.
func _on_strenum_file_requested(decl_line: String) -> void:
	var dir := _engine.strenum_dir()
	if dir.is_empty():
		return
	var enum_name := StringEnumExpander.enum_name_of(decl_line)
	if enum_name.is_empty():
		return
	var path := dir.path_join(StringEnumExpander.file_name_for(enum_name))
	if not FileAccess.file_exists(path):
		var body := StringEnumExpander.expand(decl_line)
		if body.is_empty():
			return
		DirAccess.make_dir_recursive_absolute(dir)
		_write_file(path, body)
		_engine.refresh_file(path, body)
		_file_tree.refresh()
		_rebuild_highlighters()  # the new strenum's name now colours in already-open files
		DebugLog.line("[strenum] created %s" % path)
	_reveal_strenum(path)

## Populates the strenum panel from the current project and restores its last open state. Runs during
## startup with `_restoring` set so the populate doesn't steal focus or spawn a diagnostics pass per tab.
func _setup_strenum_panel() -> void:
	_restoring = true
	_populate_strenum_panel()
	_restoring = false
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.STRENUM_PANEL_OPEN, false):
		_strenum_panel.open()

## Toggle the strenum panel (Ctrl+Shift+E). Re-populates first so any file added since startup shows.
func _toggle_strenum_panel() -> void:
	_populate_strenum_panel()
	_strenum_panel.toggle()
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.STRENUM_PANEL_OPEN, _strenum_panel.is_open())

func _on_strenum_close() -> void:
	_strenum_panel.close()
	Settings.set_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.STRENUM_PANEL_OPEN, false)

## Clears the strenum panel's tabs and repopulates from the newly-opened project (on a folder switch).
func _reset_strenum_panel() -> void:
	if _strenum_group == null:
		return
	for path in _strenum_group.tab_strip.ordered_paths():
		_strenum_group.store.close(path)
	_setup_strenum_panel()

# --- Split editor groups ----------------------------------------------------

## Opens `path` in a group beside the active one (mid-click → other panel). Splits the active group
## side-by-side on first use; an already-open file is focused where it lives.
func _open_in_other_group(path: String) -> void:
	if _tree.has_path(path):
		_focus_path(path)
		return
	_active_group = _other_or_split()
	_open_path(path)

## A sibling group to open into: the first non-focused leaf if any, else a fresh side-by-side split.
func _other_or_split() -> EditorGroup:
	for group in _tree.groups():
		if group != _active_group:
			return group
	return _tree.split(_active_group, true, true)  # HSplit, new group on the right

## A tab was dragged onto `target`: a centre drop moves the doc into it; an edge drop splits `target`
## along that edge (new group on that side) and moves the doc into the new group.
func _on_tab_dropped(target: EditorGroup, path: String, edge: EditorGroup.Edge) -> void:
	if not _tree.has_path(path):
		return
	if edge == EditorGroup.Edge.CENTER:
		_move_doc(path, target)
		return
	var use_hsplit := edge == EditorGroup.Edge.LEFT or edge == EditorGroup.Edge.RIGHT
	var after := edge == EditorGroup.Edge.RIGHT or edge == EditorGroup.Edge.BOTTOM
	_move_doc(path, _tree.split(target, use_hsplit, after))

## Moves document `path` into `target`, preserving its buffer + caret (the same EditorDocument object
## is adopted). Closing the source tab collapses the source group if it empties.
func _move_doc(path: String, target: EditorGroup) -> void:
	var source := _tree.group_of(path)
	if source == null or source == target:
		return
	var doc := source.store.get_document(path)
	if doc == null:
		return
	var src_view := source.views[path]
	var caret := Vector2i(src_view.get_caret_line(), src_view.get_caret_column())
	source.store.close(path)
	_active_group = target
	target.store.adopt(doc)
	var new_view := _view_anywhere(path)
	if new_view != null:
		new_view.set_caret_line(caret.x)
		new_view.set_caret_column(caret.y)

# --- Store reactions (per group) --------------------------------------------

## True for synthetic engine-documentation tabs (`godot-doc://Class`) — not real files.
func _is_doc_path(path: String) -> bool:
	return path.begins_with(DOC_SCHEME)

## True for the single synthetic Settings tab (godot-settings://Settings) — not a real file.
func _is_settings_path(path: String) -> bool:
	return path == SETTINGS_PATH

## True for any synthetic tab (doc page or the Settings tab) — never indexed/saved/persisted.
func _is_synthetic_path(path: String) -> bool:
	return _is_doc_path(path) or _is_settings_path(path)

func _on_document_opened(doc: EditorDocument, group: EditorGroup) -> void:
	if _is_doc_path(doc.path):
		# A read-only documentation page (RichTextLabel), not a code view — never indexed as a file.
		group.doc_views[doc.path] = _create_doc_view(doc, group)
	elif _is_settings_path(doc.path):
		group.settings_views[doc.path] = _create_settings_view(group)
	else:
		_engine.refresh_file(doc.path, doc.text)
		group.views[doc.path] = _create_view(doc, group)
	group.tab_strip.add_document(doc)
	_save_session()

func _on_document_closed(path: String, group: EditorGroup) -> void:
	group.tab_strip.remove_document(path)
	if group.views.has(path):
		var view: CodeEditorView = group.views[path]
		if view == group.active_view:
			group.active_view = null
		view.queue_free()
		group.views.erase(path)
	if group.doc_views.has(path):
		var page: DocPageView = group.doc_views[path]
		if page == group.active_doc_view:
			group.active_doc_view = null
		page.queue_free()
		group.doc_views.erase(path)
	if group.settings_views.has(path):
		var settings: SettingsView = group.settings_views[path]
		if settings == group.active_settings_view:
			group.active_settings_view = null
		settings.queue_free()
		group.settings_views.erase(path)
	if path == group.preview_path:
		group.preview_path = ""
	_carets.erase(path)
	_unvalidated.erase(path)
	if _diagnostics != null:
		_diagnostics.clear_file(path)
		_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
	_save_session()
	# Collapse an emptied group back into its sibling (never the last group).
	if group.is_empty() and _tree.group_count() > 1:
		_tree.remove(group)
		if _active_group == group:
			_set_active_group(_tree.any_group())

func _on_active_changed(doc: EditorDocument, group: EditorGroup) -> void:
	# Feed the navigation tracker the now-focused location (a tab switch is a jump it records). It
	# keeps its own "current" rather than reading the outgoing view, which preview-tab replacement may
	# already have freed. Doc-page tabs are skipped, so leaving one returns to the last real file.
	# Recording is suppressed during session restore and Back/Forward jumps (see set_suppressed).
	if not _is_synthetic_path(doc.path):
		_nav.note(doc.path, _carets.get(doc.path, Vector2i.ZERO))
	if group.active_view != null:
		group.active_view.visible = false
		group.active_view = null
	if group.active_doc_view != null:
		group.active_doc_view.visible = false
		group.active_doc_view = null
	if group.active_settings_view != null:
		group.active_settings_view.visible = false
		group.active_settings_view = null
	if group.views.has(doc.path):
		var view: CodeEditorView = group.views[doc.path]
		view.visible = true
		view.queue_redraw()
		view.grab_focus()
		group.active_view = view
	elif group.doc_views.has(doc.path):
		var page: DocPageView = group.doc_views[doc.path]
		page.visible = true
		group.active_doc_view = page
	elif group.settings_views.has(doc.path):
		var settings: SettingsView = group.settings_views[doc.path]
		settings.visible = true
		group.active_settings_view = settings
	group.tab_strip.set_active(doc.path)
	_set_active_group(group)  # activating a doc focuses its group
	# Check the focused file for errors + lint warnings (once on focus — not on bulk restore).
	# Documentation/settings tabs aren't files — never compile/lint them.
	if _diagnostics != null and not _restoring and not _is_synthetic_path(doc.path):
		_diagnostics.check(doc.path)
		_diagnostics.request_lint(doc.path, doc.text)
	_save_session()

func _on_tab_activated(path: String, group: EditorGroup) -> void:
	group.store.set_active(path)

func _create_view(doc: EditorDocument, group: EditorGroup) -> CodeEditorView:
	var view := CodeEditorView.new()
	# `_on_active_changed` hides whichever view is not active; the active one stays
	# visible. The view fills the host via set_anchors_and_offsets_preset in _configure.
	group.editor_host.add_child(view)
	view.bind_document(doc, _make_highlighter(doc.text), _tab_size())
	view.text_edited.connect(group.tab_strip.update_modified)
	view.text_edited.connect(_on_view_edited)
	view.caret_moved.connect(_on_view_caret_moved)
	view.completion_requested.connect(_completion.on_completion_requested.bind(view))
	view.line_left.connect(_auto_type.on_line_left)
	# Auto-type's rewrite is deferred (view-lifetime safety), so this validate sees pre-rewrite text;
	# `_on_auto_type_rewrite_applied` re-validates once the deferred rewrite actually lands.
	view.line_left.connect(_on_view_line_left)
	view.text_edited.connect(_auto_save.request)
	view.text_edited.connect(_auto_format.request)
	view.trait_import_requested.connect(_trait.offer_imports)
	view.trait_expand_requested.connect(_trait.expand_import)
	view.context_menu_requested.connect(_on_editor_context.bind(view))
	view.focus_entered.connect(_on_view_focus_entered.bind(group))
	view.drop_received.connect(_on_view_drop_received.bind(group))
	view.set_trait_provider(_trait.trait_names)
	view.set_hover_provider(_hover_card_bbcode.bind(view))
	view.set_type_hint_provider(_engine.inferred_decl_type)
	view.set_link_provider(_link_target_at.bind(view))
	view.set_enum_key_provider(_engine.enum_key_names)
	view.set_completion_trigger_check(_is_completion_trigger)
	view.go_to_definition_requested.connect(_go_to_definition_at.bind(view))
	view.strenum_file_requested.connect(_on_strenum_file_requested)
	return view

## True when a key event matches the (rebindable) force-completion shortcut. Injected into every
## view so the trigger key follows the registry while the popup-prefix trick stays view-local.
func _is_completion_trigger(key: InputEventKey) -> bool:
	return _shortcuts.match_action(key) == ShortcutActions.TRIGGER_COMPLETION

## Hover provider: the BBCode card for the symbol under (line, column) in `view` — an engine
## type/member signature (SymbolCard), or, for a local var/const/parameter, its resolved type
## (LocalSymbolCard). "" when nothing resolves. Decoupled from the view (see set_hover_provider).
func _hover_card_bbcode(line: int, column: int, view: CodeEditorView) -> String:
	if view.document == null:
		return ""
	# A user-declared member on a project receiver (`myFoo.bar`) — claimed before native_symbol_at, whose
	# member-access fallback would otherwise point at the native base class.
	var member := _engine.member_symbol_at(view.text, line, column)
	if not member.is_empty():
		return LocalSymbolCard.render(member)
	var native := _engine.native_symbol_at(view.text, view.document.path, line, column)
	if not native.is_empty():
		if String(native.member).is_empty():
			var page := DocXmlSource.page(native.cls)
			return SymbolCard.cls(native.cls, page.chain, page.brief)
		var doc := DocXmlSource.member(native.cls, native.member)
		return SymbolCard.member(doc) if doc != null else ""
	# Not an engine symbol: fall back to a local var/const/parameter type card.
	var local := _engine.local_symbol_at(view.text, line, column)
	return LocalSymbolCard.render(local) if not local.is_empty() else ""

## Builds the read-only documentation page for a `godot-doc://` tab (its EditorDocument's text is the
## rendered BBCode). Focusing the page activates its group, like a code view.
func _create_doc_view(doc: EditorDocument, group: EditorGroup) -> DocPageView:
	var view := DocPageView.new()
	group.editor_host.add_child(view)
	view.display(doc.text)
	view.focus_taken.connect(_set_active_group.bind(group))
	return view

## Builds the Settings tab content. A fresh SettingsView is created each time the tab is
## (re)opened — the tab is ephemeral, freed on close, so wiring is redone every time.
func _create_settings_view(group: EditorGroup) -> SettingsView:
	var view := SettingsView.new()
	group.editor_host.add_child(view)
	view.setup(_shortcuts)
	view.focus_taken.connect(_set_active_group.bind(group))
	view.customize_return_types_requested.connect(_return_type_list_dialog.open)
	return view

## A tab was dropped onto a view's editing area (CodeEdit forwards what its own mouse_filter would
## otherwise swallow — see `EditorGroup.accept_drop`).
func _on_view_drop_received(global_pos: Vector2, path: String, group: EditorGroup) -> void:
	group.accept_drop(global_pos, path)

func _on_view_caret_moved(doc: EditorDocument, line: int, column: int) -> void:
	_status_bar.set_caret_position(line, column)
	_carets[doc.path] = Vector2i(line, column)
	# Feed every caret move to the tracker: it follows small moves and records a back-history entry on
	# a large same-file jump (e.g. click far away / Page Down / go-to-def in the same file).
	_nav.note(doc.path, Vector2i(line, column))
	_update_signature_help()

func _on_view_edited(doc: EditorDocument) -> void:
	if doc.path == _active_group.preview_path:
		_active_group.preview_path = ""  # editing a preview tab promotes it to a permanent tab
	# Defer all validation to when the user settles on the line (see `_on_view_line_left`), so the
	# Problems panel doesn't churn over half-typed code.
	_unvalidated[doc.path] = true
	_update_signature_help()

## Refreshes the floating parameter hint for the active view's caret: shows the enclosing call's
## signature (active arg highlighted) or hides when the caret isn't inside a resolvable call. Driven by
## caret moves + edits; the popup is non-focus-stealing so typing continues underneath.
func _update_signature_help() -> void:
	if _signature_help == null:
		return
	var view := _active_group.active_view
	if view == null or view.document == null \
			or not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.SIGNATURE_HELP, true):
		_signature_help.hide_help()
		return
	var line := view.get_caret_line()
	var column := view.get_caret_column()
	var sig := _engine.signature_at(view.text, line, column)
	if sig.is_empty():
		_signature_help.hide_help()
		return
	var caret_rect := view.get_rect_at_line_column(line, column)
	_signature_help.show_for(sig, view.get_global_transform() * Vector2(caret_rect.position))

## Validation runs when the caret leaves the edited line or the view loses focus (both raise
## `line_left`) — never while typing. No-op until the doc actually has pending edits.
func _on_view_line_left(view: CodeEditorView, _line_index: int) -> void:
	if view.document == null or not _unvalidated.get(view.document.path, false):
		return
	_validate_doc(view.document)

## Auto-type's rewrite lands one frame after `line_left` (deferred — see AutoTypeController — to
## survive a since-freed view), so `_on_view_line_left` above has already validated the pre-rewrite
## text. Re-validate now so diagnostics reflect the auto-typed line, not the stale one.
func _on_auto_type_rewrite_applied(doc: EditorDocument) -> void:
	_validate_doc(doc)

## Saves the settled doc (so the subprocess compiler check reads the latest text), then runs the
## compiler check + in-process lint and clears its pending-edit flag.
func _validate_doc(doc: EditorDocument) -> void:
	if _diagnostics == null:
		return
	_unvalidated.erase(doc.path)
	if doc.is_modified:
		_persist(doc)
	_diagnostics.check(doc.path)
	_diagnostics.request_lint(doc.path, doc.text)

# --- Commands ---------------------------------------------------------------

func _on_tab_close_requested(path: String, group: EditorGroup) -> void:
	_record_closed(path)
	group.store.close(path)

func _on_tab_context(path: String, screen_pos: Vector2, group: EditorGroup) -> void:
	# Right-clicking a tab in another (unfocused) group focuses that group + its clicked tab first,
	# so the menu always acts on — and leaves the user in — the panel they clicked. set_active is a
	# no-op when the tab is already this group's active doc, so grab focus explicitly to cover the
	# unfocused-group-whose-active-tab-is-clicked case.
	group.store.set_active(path)
	if group.views.has(path):
		group.views[path].grab_focus()
	_context_group = group
	_tab_menu.show_for(path, group.tab_strip.is_pinned(path), Vector2i(screen_pos), \
		FileIconStore.has_icon(path), TabLabelModeStore.mode_of(path))

## Applies a tab context-menu action to the group whose menu was opened (`_context_group`). Bulk-close
## actions skip pinned tabs; "Close" closes the clicked tab regardless.
func _on_tab_action(action: TabContextMenu.Action, path: String) -> void:
	var group := _context_group
	if group == null:
		return
	match action:
		TabContextMenu.Action.PIN:
			var doc := group.store.get_document(path)
			if doc != null:
				group.tab_strip.set_pinned(doc, not group.tab_strip.is_pinned(path))
		TabContextMenu.Action.SET_ICON:
			_pending_icon_path = path
			_icon_dialog.open("Tab Icon", "Icon for '%s':" % path.get_file(), FileIconStore.icon_of(path))
		TabContextMenu.Action.REMOVE_ICON:
			FileIconStore.clear(path)
			_refresh_tab_label(path)
		TabContextMenu.Action.LABEL_NAME, TabContextMenu.Action.LABEL_ICON, \
		TabContextMenu.Action.LABEL_BOTH, TabContextMenu.Action.LABEL_ICON_SHORT:
			TabLabelModeStore.set_mode(path, TabContextMenu.mode_for(action))
			_refresh_tab_label(path)
		TabContextMenu.Action.CLOSE:
			_record_closed(path)
			group.store.close(path)
		TabContextMenu.Action.CLOSE_OTHERS:
			for p in group.tab_strip.ordered_paths():
				if p != path and not group.tab_strip.is_pinned(p):
					_record_closed(p)
					group.store.close(p)
		TabContextMenu.Action.CLOSE_RIGHT:
			for p in group.tab_strip.paths_to_right(path):
				if not group.tab_strip.is_pinned(p):
					_record_closed(p)
					group.store.close(p)
		TabContextMenu.Action.CLOSE_ALL:
			for p in group.tab_strip.ordered_paths():
				if not group.tab_strip.is_pinned(p):
					_record_closed(p)
					group.store.close(p)

## The icon picker committed a (possibly empty) emoji for the path it was opened on; persist + repaint.
func _on_icon_submitted(icon: String) -> void:
	if _pending_icon_path.is_empty():
		return
	FileIconStore.set_icon(_pending_icon_path, icon)
	_refresh_tab_label(_pending_icon_path)
	_pending_icon_path = ""

## Repaints a file's label everywhere it shows after its icon/mode changed: its tab in every group
## that has it open (a split may show the same file twice) and its file-tree row. In-place — no disk
## rebuild — so tree expand/scroll state survives.
func _refresh_tab_label(path: String) -> void:
	for group in _managed_groups():
		var doc := group.store.get_document(path)
		if doc != null:
			group.tab_strip.refresh_title(doc)
	_file_tree.relabel()

func _on_folder_selected(dir: String) -> void:
	# Build the class index before populating the tree, so file rows resolve their class colour on the
	# first pass (the tree's colour resolver reads the engine index).
	_engine.set_project(dir)
	if _trait != null:
		_trait.build(dir)
	_file_tree.set_root(dir)
	Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.LAST_PROJECT_DIR, dir)
	_reset_strenum_panel()  # the new project has its own strenum/ folder

func _on_file_requested(path: String, mode: int) -> void:
	match mode:
		ProjectFileTree.Mode.PREVIEW:
			_open_preview(path)
		ProjectFileTree.Mode.NEW_TAB:
			_open_new_tab(path)
		ProjectFileTree.Mode.SPLIT:
			_open_in_other_group(path)
		ProjectFileTree.Mode.FOCUS_OR_OPEN:
			if _tree.has_path(path):
				_focus_path(path)
			else:
				_open_preview(path)

# --- File-system operations (Explorer tools on the project tree) -------------

## Mid-click on the file panel's scrollbar fits the left column to the widest visible row.
func _on_tree_autosize(width: float) -> void:
	_main_split.split_offset = int(clampf(width, 140.0, 600.0))

func _on_file_context(path: String, screen_pos: Vector2) -> void:
	var is_dir := DirAccess.dir_exists_absolute(path)
	_file_menu.show_for(path, Vector2i(screen_pos), is_dir, HiddenPathsStore.is_hidden(path), is_dir and FolderColorStore.has_color(path))

func _on_file_action(action: FileContextMenu.Action, path: String) -> void:
	_pending_file_path = path
	_pending_file_action = action
	match action:
		FileContextMenu.Action.OPEN:
			_open_new_tab(path)
		FileContextMenu.Action.RENAME:
			_file_name_dialog.open("Rename File", "New name for '%s':" % path.get_file(), path.get_file().get_basename())
		FileContextMenu.Action.DELETE:
			_delete_dialog.dialog_text = "Delete '%s'? This cannot be undone." % path.get_file()
			_delete_dialog.popup_centered()
		FileContextMenu.Action.NEW_FILE:
			_file_name_dialog.open("New File", "New script name in '%s':" % _new_file_dir(path).get_file(), "new_script")
		FileContextMenu.Action.TOGGLE_HIDE:
			_toggle_hidden(path)
		FileContextMenu.Action.SET_FOLDER_COLOR:
			_open_folder_color_dialog(path)
		FileContextMenu.Action.RESET_FOLDER_COLOR:
			FolderColorStore.clear(path)
			_file_tree.recolor()

func _on_file_name_submitted(new_name: String) -> void:
	match _pending_file_action:
		FileContextMenu.Action.RENAME:
			_relocate_file(_pending_file_path, _pending_file_path.get_base_dir().path_join(new_name + "." + ProjectFileTree.SCRIPT_EXT))
		FileContextMenu.Action.NEW_FILE:
			_create_file(_new_file_dir(_pending_file_path), new_name)

func _on_delete_confirmed() -> void:
	_delete_file(_pending_file_path)

## The directory a "New File" should land in: the folder itself when right-clicked directly,
## else the parent of the right-clicked file.
func _new_file_dir(path: String) -> String:
	return path if DirAccess.dir_exists_absolute(path) else path.get_base_dir()

func _toggle_hidden(path: String) -> void:
	if HiddenPathsStore.is_hidden(path):
		HiddenPathsStore.unhide(path)
	else:
		HiddenPathsStore.hide(path)
	_file_tree.refresh()

func _open_folder_color_dialog(path: String) -> void:
	_pending_folder_color_path = path
	_folder_color_dialog.open("Folder Colour", "Colour for folder '%s':" % path.get_file(), _file_tree.current_color_of(path))

## Live preview as the user drags the picker: stage the colour in the store's transient (non-persisted)
## layer and repaint the tree, so it shows the change without committing it to disk.
func _on_folder_color_preview(color: Color) -> void:
	if _pending_folder_color_path.is_empty():
		return
	FolderColorStore.set_preview(_pending_folder_color_path, color)
	_file_tree.recolor()

func _on_folder_color_picked(color: Color) -> void:
	FolderColorStore.clear_preview()
	if _pending_folder_color_path.is_empty():
		return
	FolderColorStore.set_color(_pending_folder_color_path, color)
	_file_tree.recolor()
	_pending_folder_color_path = ""

## Cancel/close: drop the transient preview and repaint back to the persisted colour (rollback).
func _on_folder_color_cancelled() -> void:
	FolderColorStore.clear_preview()
	_file_tree.recolor()
	_pending_folder_color_path = ""

## Moves/renames a file on disk and keeps an open tab in sync (persist if dirty, close, then reopen
## at the new path). Refreshes the project indexes + tree so class/trait lookups stay correct.
func _relocate_file(src: String, dest: String) -> void:
	if dest == src or FileAccess.file_exists(dest):
		return
	var owner := _tree.group_of(src)
	if owner != null:
		var doc := owner.store.get_document(src)
		if doc != null and doc.is_modified:
			_persist(doc)
		owner.store.close(src)
	if DirAccess.rename_absolute(src, dest) != OK:
		return
	FileIconStore.rename(src, dest)        # keep the file's icon + label mode attached across the move
	TabLabelModeStore.rename(src, dest)
	_reindex_project()
	if owner != null:
		_open_new_tab(dest)

func _move_file(src: String, target_dir: String) -> void:
	_relocate_file(src, target_dir.path_join(src.get_file()))

func _create_file(dir: String, base: String) -> void:
	var dest := dir.path_join(base + "." + ProjectFileTree.SCRIPT_EXT)
	if not FileAccess.file_exists(dest):
		var file := FileAccess.open(dest, FileAccess.WRITE)
		if file == null:
			return
		file.store_string("extends Node\n")
		file.close()
		_reindex_project()
	_open_new_tab(dest)

func _delete_file(path: String) -> void:
	var owner := _tree.group_of(path)
	if owner != null:
		owner.store.close(path)
	DirAccess.remove_absolute(path)
	FileIconStore.clear(path)              # drop the now-orphaned icon + label-mode overrides
	TabLabelModeStore.clear(path)
	_reindex_project()

## Re-points the project indexes and rebuilds the tree after a file-system change (same refresh the
## folder-open path does, minus changing the root).
func _reindex_project() -> void:
	var root := _file_tree.root_dir()
	_engine.set_project(root)
	if _trait != null:
		_trait.build(root)
	_refresh_class_colors()

## Builds a GDScript highlighter for `text`, bundling project class names + trait names so the
## factory can colour user types/traits (through SyntaxColors, honouring user colour overrides).
func _make_highlighter(text: String) -> CodeHighlighter:
	return GdScriptHighlighterFactory.create(text, _engine.project_class_names(), _trait_names(), _engine.strenum_highlight_names())

func _trait_names() -> PackedStringArray:
	return _trait.trait_names() if _trait != null else PackedStringArray()

## Re-applies highlighters to every open view across all groups (after a syntax-colour change).
func _rebuild_highlighters() -> void:
	for view in _all_views():
		if view.document != null:
			view.syntax_highlighter = _make_highlighter(view.document.text)

## The syntax colour of the class declared in `path` (mirrors the highlighter's class/strenum
## colouring, honouring per-name overrides), or a transparent colour when the file declares no
## class_name. Drives the tab swatches + file-tree row colours.
func _class_color_for_path(path: String) -> Color:
	var declared := _engine.class_name_at_path(path)
	if declared.is_empty():
		return Color(0, 0, 0, 0)
	if _engine.is_strenum_path(path):
		return SyntaxColors.strenum_color(declared)
	return SyntaxColors.user_class_color(declared)

## The tab swatch colour for `path`: shown only when the declared class/strenum has an explicit
## per-name colour override — a category-level or default colour leaves the tab iconless, unlike
## the full cascade `_class_color_for_path` uses for file-tree row tinting.
func _tab_swatch_color_for_path(path: String) -> Color:
	var declared := _engine.class_name_at_path(path)
	if declared.is_empty() or not SyntaxColors.has_user_override(declared):
		return Color(0, 0, 0, 0)
	return SyntaxColorStore.color_of(SyntaxColorStore.name_id(declared))

## Re-applies the class-colour swatch on every group's tabs (cheap — no disk access).
func _refresh_tab_colors() -> void:
	for group in _tree.groups():
		group.tab_strip.refresh_icons()

## Re-tints class-colour UI in place (tab swatches + existing file-tree rows) without a disk rebuild —
## safe to call frequently (saves, live colour preview); preserves the tree's expand/scroll state.
func _recolor_class_ui() -> void:
	_refresh_tab_colors()
	_file_tree.recolor()

## Re-applies all class-colour-driven UI after the project class *set* changed (files added/removed/
## renamed). Rebuilds the tree from disk, so reserve it for structural changes.
func _refresh_class_colors() -> void:
	_refresh_tab_colors()
	_file_tree.refresh()

# --- Editor context menu (right-click): nav + syntax colours + enum convert --

## Builds the right-click menu for the token under the cursor: navigation, colour customisation for
## the token's type/category/name, and enum⇄strenum convert when applicable. Moves the caret to the
## clicked token first so the nav actions operate on it.
func _on_editor_context(line: int, column: int, screen_pos: Vector2, view: CodeEditorView) -> void:
	if view != _active_group.active_view:
		return
	view.set_caret_line(line)
	view.set_caret_column(column)
	# A click on a function's return type overrides every other entry: offer only types (the
	# return-type picker), so the user can replace `void` and seed a default return.
	var span := ReturnTypeSugar.return_type_span(view.get_line(line))
	if not span.is_empty() and column >= int(span.start) and column <= int(span.end):
		_show_return_type_menu(view, line, screen_pos)
		return
	var info := _engine.classify_token(view.text, line, column, _trait_names())
	var name: String = info.name
	var category: int = info.category
	var labels: Array[String] = []
	var actions: Array[Callable] = []
	labels.append("Go to Definition")
	actions.append(_go_to_definition)
	labels.append("Find in Project")
	actions.append(_search.open)
	if not name.is_empty() and category != CompletionEngine.TokenCategory.BUILTIN_TYPE and category != CompletionEngine.TokenCategory.NUMERIC_TYPE:
		labels.append("Rename Symbol")
		actions.append(_rename_symbol)
	_append_color_actions(labels, actions, name, category)
	if category == CompletionEngine.TokenCategory.ENUM:
		labels.append("-")
		actions.append(Callable())
		labels.append("Convert to string enum")
		actions.append(_convert_enum.bind(name))
	if view.get_line(line).strip_edges().begins_with("strenum "):
		labels.append("Convert to enum")
		actions.append(_convert_strenum.bind(line))
	_append_string_type_actions(labels, actions, view.get_line(line), line)
	_append_dict_fill_action(labels, actions, view, line)
	_editor_menu.show_actions(labels, actions, Vector2i(screen_pos))

## Adds a "Fill all enum keys" entry when `line` is (or sits inside) a typed Dictionary literal whose
## key type is an enum-like type with resolvable members — pre-filling every member as a key with the
## value type's zero default.
func _append_dict_fill_action(labels: Array[String], actions: Array[Callable], view: CodeEditorView, line: int) -> void:
	var decl_line := _dict_decl_line_for(view, line)
	if decl_line < 0:
		return
	var types := DictKeyFill.parse_types(view.get_line(decl_line))
	var key_type: String = types.get("key_type", "")
	if _engine.enum_key_names(view.text, key_type).is_empty():
		return
	labels.append("-")
	actions.append(Callable())
	labels.append("Fill all enum keys")
	actions.append(_fill_dict_enum_keys.bind(view, decl_line))

## The line index of the Dictionary declaration enclosing (or equal to) `line`, or -1. A click on the
## decl line itself, or on an entry line below it before the closing `}`, both resolve to the decl.
func _dict_decl_line_for(view: CodeEditorView, line: int) -> int:
	if not DictKeyFill.parse_types(view.get_line(line)).is_empty():
		return line
	var i := line - 1
	while i >= 0:
		var t := view.get_line(i)
		if not DictKeyFill.parse_types(t).is_empty() and t.contains("{"):
			return i
		if t.contains("}"):
			return -1
		i -= 1
	return -1

## Replaces the body of the enum-keyed Dictionary literal opened on `decl_line` with one entry per
## enum member (value = the value type's zero default), splicing between the `{` and `}`.
func _fill_dict_enum_keys(view: CodeEditorView, decl_line: int) -> void:
	var decl_text := view.get_line(decl_line)
	var types := DictKeyFill.parse_types(decl_text)
	var key_type: String = types.get("key_type", "")
	var value_type: String = types.get("value_type", "")
	var keys := _engine.enum_key_names(view.text, key_type)
	if keys.is_empty():
		return
	var open := decl_text.find("{")
	if open < 0:
		return
	# Find the closing brace: same line, or the first later line whose content is `}`.
	var close_line := decl_line
	var indent := decl_text.substr(0, decl_text.length() - decl_text.strip_edges(true, false).length())
	if not decl_text.substr(open + 1).contains("}"):
		var i := decl_line + 1
		while i < view.get_line_count():
			if view.get_line(i).strip_edges().begins_with("}"):
				close_line = i
				break
			i += 1
		if close_line == decl_line:
			return
	var block := DictKeyFill.fill_block(indent + "\t", keys, value_type)
	var head := decl_text.substr(0, open + 1)
	var new_text := head + "\n" + block + "\n" + indent + "}"
	view.replace_dict_literal(decl_line, close_line, new_text)

## Builds + shows the return-type picker (only types, incl. strenums as StringName) for the func on
## `line`. Each pick rewrites the `-> Type` and seeds a default return.
func _show_return_type_menu(view: CodeEditorView, line: int, screen_pos: Vector2) -> void:
	# The picker tree follows the user's saved layout (reorder + groups); it's rebuilt on every
	# right-click so settings-panel edits take effect immediately, with no refresh signal.
	var tree := ReturnTypeCatalog.build(
		ReturnTypeLayoutStore.current(),
		DocumentScanner.enum_values(view.text),
		_engine.project_class_names(),
		_engine.strenum_class_names())
	var entries: Array = []
	for entry in tree:
		if entry.has("group"):
			var items: Array = []
			for opt in entry.items:
				items.append(_return_type_leaf(view, line, opt))
			entries.append({group = str(entry.group), items = items})
		else:
			entries.append(_return_type_leaf(view, line, entry))
	_return_type_menu.show_tree(entries, Vector2i(screen_pos))

## A render-tree leaf for one catalog option: its label, editor syntax colour, and the apply action.
func _return_type_leaf(view: CodeEditorView, line: int, opt: Dictionary) -> Dictionary:
	return {
		label = str(opt.label),
		color = _return_type_color(opt),
		action = _apply_return_type.bind(view, line, str(opt.type), str(opt.default)),
	}

## The editor syntax colour for a return-type option (per-name override → category → default), so the
## picker swatches each entry like the editor paints that token. Mirrors GdScriptHighlighterFactory.
func _return_type_color(opt: Dictionary) -> Color:
	match int(opt.kind):
		ReturnTypeCatalog.Kind.ENUM:
			return SyntaxColors.enum_color(str(opt.label))
		ReturnTypeCatalog.Kind.CLASS:
			return SyntaxColors.user_class_color(str(opt.label))
		ReturnTypeCatalog.Kind.STRENUM:
			return SyntaxColors.strenum_color(str(opt.label))
		_:
			return SyntaxColors.type_color(str(opt.type))  # BUILTIN, incl. void

## Applies a chosen return type to the func on `line`: swaps the `-> Type`, then (when the body has no
## `return` yet) appends `return <default>`. One whole-buffer edit so the document/lint stay in sync.
func _apply_return_type(view: CodeEditorView, line: int, new_type: String, default_value: String) -> void:
	if view != _active_group.active_view:
		return
	var header := ReturnTypeSugar.replace_return_type(view.get_line(line), new_type)
	var span := ReturnTypeSugar.return_type_span(header)
	var caret_col: int = int(span.end) if not span.is_empty() else header.length()
	var lines := view.text.split("\n")
	if line < 0 or line >= lines.size():
		return
	lines[line] = header
	var working := "\n".join(lines)
	var seeded := ReturnInserter.with_return(working, line, default_value)
	var final_text: String = seeded.text if not seeded.is_empty() else working
	# set_document_text replaces the whole buffer (scroll resets, then re-adjusts to the caret line —
	# dragging the edited func to the viewport bottom). Pin the first visible line across it.
	var anchor := ScrollAnchor.new(view)
	view.set_document_text(final_text, line, caret_col)
	anchor.restore()

## On a var/const declaration line, offers the StringName⇄String escape hatch. The IDE makes every
## string literal a StringName by default, so "Convert to String" is the only way to get a plain
## String (it pins an explicit `: String` so widening can't re-promote it); the reverse is offered on
## an explicit-String line for symmetry.
func _append_string_type_actions(labels: Array[String], actions: Array[Callable], line_text: String, line: int) -> void:
	var string_decl := StringTypeConvert.to_string_decl(line_text)
	if not string_decl.is_empty():
		labels.append("-")
		actions.append(Callable())
		labels.append("Convert to String")
		actions.append(_convert_string_type.bind(line, string_decl))
		return
	var to_sname := StringTypeConvert.to_stringname_decl(line_text)
	if not to_sname.is_empty():
		labels.append("-")
		actions.append(Callable())
		labels.append("Convert to StringName")
		actions.append(_convert_string_type.bind(line, to_sname))

func _convert_string_type(line: int, new_text: String) -> void:
	if _active_group.active_view == null:
		return
	_active_group.active_view.apply_quick_fix(line, new_text)

## Appends the "Set colour …" (+ category + reset) entries for the classified token.
func _append_color_actions(labels: Array[String], actions: Array[Callable], name: String, category: int) -> void:
	match category:
		CompletionEngine.TokenCategory.BUILTIN_TYPE:
			_color_entries(labels, actions, "Set colour: type '%s'" % name, SyntaxColorStore.type_id(name), "Set colour: all built-in types", SyntaxColorStore.CAT_BUILTIN_TYPE)
		CompletionEngine.TokenCategory.NUMERIC_TYPE:
			_color_entries(labels, actions, "Set colour: type '%s'" % name, SyntaxColorStore.type_id(name), "Set colour: all numerics", SyntaxColorStore.CAT_NUMERIC)
		CompletionEngine.TokenCategory.USER_CLASS:
			_color_entries(labels, actions, "Set colour: class '%s'" % name, SyntaxColorStore.name_id(name), "Set colour: all user classes", SyntaxColorStore.CAT_USER_CLASS)
		CompletionEngine.TokenCategory.ENUM:
			_color_entries(labels, actions, "Set colour: enum '%s'" % name, SyntaxColorStore.name_id(name), "Set colour: all enums", SyntaxColorStore.CAT_ENUM)
		CompletionEngine.TokenCategory.TRAIT:
			_color_entries(labels, actions, "Set colour: trait '%s'" % name, SyntaxColorStore.name_id(name), "Set colour: all traits", SyntaxColorStore.CAT_TRAIT)

func _color_entries(labels: Array[String], actions: Array[Callable], specific_label: String, specific_id: StringName, category_label: String, category_id: StringName) -> void:
	labels.append("-")
	actions.append(Callable())
	labels.append(specific_label)
	actions.append(_open_color_dialog.bind(specific_id))
	if not category_label.is_empty():
		labels.append(category_label)
		actions.append(_open_color_dialog.bind(category_id))
	# Reset steps down the cascade one level: while the per-name override is set it's dropped first
	# (revealing the category colour); once only the category override remains, that's what resets.
	var reset_label := ""
	if SyntaxColorStore.has(specific_id):
		reset_label = "Reset colour"
	elif not category_id.is_empty() and SyntaxColorStore.has(category_id):
		reset_label = "Reset category colour"
	if not reset_label.is_empty():
		labels.append(reset_label)
		actions.append(_reset_colors.bind(specific_id, category_id))

func _open_color_dialog(target_id: StringName) -> void:
	_pending_color_id = target_id
	var initial := SyntaxColorStore.color_of(target_id) if SyntaxColorStore.has(target_id) else ThemeProvider.TYPE
	_color_dialog.open("Syntax Colour", "Colour for %s:" % _color_target_label(target_id), initial)

## Human-readable description of a colour target for the picker prompt: a catalog target shows
## "Label — examples"; a per-type/per-name id shows the stripped token (e.g. type 'Vector2', 'MyClass').
func _color_target_label(id: StringName) -> String:
	var described := SyntaxColorCatalog.describe(id)
	if not described.is_empty():
		return described
	var text := String(id)
	if text.begins_with(SyntaxColorStore.PREFIX_TYPE):
		return "type '%s'" % text.trim_prefix(SyntaxColorStore.PREFIX_TYPE)
	if text.begins_with(SyntaxColorStore.PREFIX_NAME):
		return "'%s'" % text.trim_prefix(SyntaxColorStore.PREFIX_NAME)
	return "'%s'" % text

## Live preview as the user drags the picker: stage the colour in the store's transient (non-persisted)
## layer and repaint, so the editor shows the change without committing it to disk.
func _on_color_preview(color: Color) -> void:
	if _pending_color_id.is_empty():
		return
	SyntaxColorStore.set_preview(_pending_color_id, color)
	_rebuild_highlighters()
	_recolor_class_ui()  # live tab-swatch + tree-row preview (in place, no disk rebuild)

func _on_color_picked(color: Color) -> void:
	SyntaxColorStore.clear_preview()
	if _pending_color_id.is_empty():
		return
	SyntaxColorStore.set_color(_pending_color_id, color)
	_rebuild_highlighters()
	_recolor_class_ui()
	_pending_color_id = &""

## Cancel/close: drop the transient preview and repaint back to the persisted colours (rollback).
func _on_color_cancelled() -> void:
	SyntaxColorStore.clear_preview()
	_rebuild_highlighters()
	_recolor_class_ui()
	_pending_color_id = &""

func _reset_colors(specific_id: StringName, category_id: StringName) -> void:
	# Step down the resolution cascade one level per reset: clear the most-specific override that's set,
	# revealing the next colour (per-name → category → ThemeProvider default).
	if SyntaxColorStore.has(specific_id):
		SyntaxColorStore.clear(specific_id)
	elif not category_id.is_empty() and SyntaxColorStore.has(category_id):
		SyntaxColorStore.clear(category_id)
	_rebuild_highlighters()
	_recolor_class_ui()

## A bulk-colour category was chosen from the "Editor colours" submenu (empty id = reset everything).
func _on_bulk_color(category_id: StringName) -> void:
	if category_id.is_empty():
		SyntaxColorStore.clear_all()
		_rebuild_highlighters()
		_recolor_class_ui()
	else:
		_open_color_dialog(category_id)

## Converts the `enum Name { … }` block (matched by name) under the cursor into a string-enum: the
## block is removed from this file and a standalone `strenum/<name>.gd` holder is created (and revealed
## in the strenum panel), matching the folder-based strenum model.
func _convert_enum(enum_name: String) -> void:
	if _active_group.active_view == null:
		return
	var text := _active_group.active_view.text
	var re := RegEx.create_from_string("(?s)enum\\s+" + enum_name + "\\s*\\{[^}]*\\}")
	var m := re.search(text)
	if m == null:
		return
	var strenum := EnumStrenumConvert.to_strenum(m.get_string(0))
	if strenum.is_empty():
		return
	var new_text := text.substr(0, m.get_start()) + text.substr(m.get_end())
	_active_group.active_view.set_document_text(new_text, text.substr(0, m.get_start()).count("\n"), 0)
	_on_strenum_file_requested(strenum)

## Converts a `strenum Name: …` line under the cursor back to a default `enum` (indent preserved).
func _convert_strenum(line: int) -> void:
	if _active_group.active_view == null:
		return
	var line_text := _active_group.active_view.get_line(line)
	var enum_decl := EnumStrenumConvert.to_enum(line_text)
	if enum_decl.is_empty():
		return
	var indent := line_text.substr(0, line_text.length() - line_text.strip_edges(true, false).length())
	_active_group.active_view.apply_quick_fix(line, indent + enum_decl)

## Left-click: open in the active group's single reusable preview tab (already open anywhere → focus).
func _open_preview(path: String) -> void:
	if _tree.has_path(path):
		_focus_path(path)
		return
	if not _active_group.preview_path.is_empty() and _active_group.has(_active_group.preview_path):
		_active_group.store.close(_active_group.preview_path)
	_open_path(path)
	_active_group.preview_path = path

## Double-click: open as a permanent tab in the active group (already open anywhere → focus there).
func _open_new_tab(path: String) -> void:
	if path == _active_group.preview_path:
		_active_group.preview_path = ""
	if _tree.has_path(path):
		_focus_path(path)
	else:
		_open_path(path)

func _open_path(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("EditorShell: cannot open %s" % path)
		return
	var content := file.get_as_text()
	file.close()
	_active_group.store.open(path, content)

func _save_active() -> void:
	if _active_group.active_view != null and _active_group.active_view.document != null:
		# An explicit save is a deliberate "I'm done" — validate immediately.
		_validate_doc(_active_group.active_view.document)

func _autosave_modified() -> void:
	var count := 0
	for group in _managed_groups():
		for path in group.views:
			var doc := group.store.get_document(path)
			if doc != null and doc.is_modified:
				_persist(doc)
				count += 1
	if count > 0:
		DebugLog.line("[autosave] persisted %d doc(s)" % count)

func _persist(doc: EditorDocument) -> void:
	if not DocumentSaver.save_to_disk(doc):
		return
	var group := _group_of(doc.path)
	if group != null:
		group.store.mark_saved(doc.path)
	_engine.refresh_file(doc.path, doc.text)
	# Refresh highlighting so newly added enums/consts/classes get colored.
	var view := _view_anywhere(doc.path)
	if view != null:
		view.syntax_highlighter = _make_highlighter(doc.text)
	# A save may have added/removed/renamed this file's class_name — re-tint its tab swatch + tree row
	# in place (autosave hits this often; never rebuild the tree here or it would collapse while typing).
	_recolor_class_ui()
	# Re-sync trait mirrors project-wide when a trait-definition file changes.
	if _trait != null:
		_trait.on_file_saved(doc.path, doc.text)
	# NOTE: compiler diagnostics are intentionally NOT run here — auto-save persists mid-typing and
	# we don't want the Problems panel churning over half-typed lines. Validation is driven by the
	# user settling on a line / blurring the view (see `_validate_doc` / `_on_view_line_left`) and by
	# explicit save / tab activation.

func _restore_last_project() -> void:
	# Always open the default project on startup (per project decision).
	if DirAccess.dir_exists_absolute(DEFAULT_PROJECT_DIR):
		_file_tree.set_root(DEFAULT_PROJECT_DIR)
		Settings.set_string(SettingsKeys.SECTION_EDITOR, SettingsKeys.LAST_PROJECT_DIR, DEFAULT_PROJECT_DIR)

# --- Session persistence ----------------------------------------------------

## Reopens the previous session: the split layout (groups + their files) when present, else a legacy
## flat list into the single root group. Carets restored per file.
func _restore_session() -> void:
	_session.load_session()
	_restoring = true
	_nav.set_suppressed(true)  # restoring tabs isn't navigation — don't seed back-history with it
	if _session.has_layout():
		_restore_layout(_session.layout(), _active_group)
	else:
		for path in _session.open_files():
			_restore_file(_active_group, path)
	_restoring = false
	var active := _session.active_file()
	if _tree.has_path(active):
		_focus_path(active)
	_nav.set_suppressed(false)
	# Seed the navigation history with just the restored active location — restoring tabs is not a
	# trail of navigations the user should be able to Back through.
	var av := _active_group.active_view
	if av != null and av.document != null and not _is_doc_path(av.document.path):
		_nav.reset_to(av.document.path, Vector2i(av.get_caret_line(), av.get_caret_column()))
	else:
		_nav.reset_to("", Vector2i.ZERO)

## Rebuilds one layout node into `group`: a split node splits `group` and recurses; a leaf opens its
## files (in tab order) into `group` and restores its active tab.
func _restore_layout(node: Dictionary, group: EditorGroup) -> void:
	if bool(node.get(SessionStore.LK_SPLIT, false)):
		var children: Array = node.get(SessionStore.LK_CHILDREN, [])
		if children.size() != 2:
			return
		var new_group := _tree.split(group, bool(node.get(SessionStore.LK_HORIZONTAL, true)), true)
		var container := group.get_parent()
		if container is SplitContainer:
			(container as SplitContainer).split_offset = int(node.get(SessionStore.LK_OFFSET, 0))
		_restore_layout(children[0], group)
		_restore_layout(children[1], new_group)
	else:
		var files: PackedStringArray = node.get(SessionStore.LK_FILES, PackedStringArray())
		for path in files:
			_restore_file(group, path)
		var active: String = node.get(SessionStore.LK_ACTIVE, "")
		if group.has(active):
			group.store.set_active(active)

func _restore_file(group: EditorGroup, path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	_open_path_in(group, path)
	var caret := _session.caret_of(path)
	var view := _view_anywhere(path)
	if view != null:
		view.set_caret_line(caret.x)
		view.set_caret_column(caret.y)
		_carets[path] = caret

## Opens `path` into a specific group (used during layout restore).
func _open_path_in(group: EditorGroup, path: String) -> void:
	_active_group = group
	_open_path(path)

## Snapshots the split layout: a leaf = {files, active}; a split = {split, h, offset, children[2]}.
func _capture_layout() -> Dictionary:
	if _tree.holder().get_child_count() == 0:
		return {}
	return _capture_node(_tree.holder().get_child(0))

func _capture_node(node: Node) -> Dictionary:
	if node is EditorGroup:
		var group := node as EditorGroup
		# Documentation/settings tabs are synthetic (no file on disk) — keep them out of the session.
		var files := PackedStringArray()
		for path in group.tab_strip.ordered_paths():
			if not _is_synthetic_path(path):
				files.append(path)
		var active := group.active_view.document.path if group.active_view != null and group.active_view.document != null else ""
		if _is_doc_path(active):
			active = ""
		return {SessionStore.LK_FILES: files, SessionStore.LK_ACTIVE: active}
	if node is SplitContainer:
		var container := node as SplitContainer
		return {
			SessionStore.LK_SPLIT: true,
			SessionStore.LK_HORIZONTAL: node is HSplitContainer,
			SessionStore.LK_OFFSET: container.split_offset,
			SessionStore.LK_CHILDREN: [_capture_node(container.get_child(0)), _capture_node(container.get_child(1))],
		}
	return {}

func _save_session() -> void:
	if _restoring:
		return
	var open_paths := PackedStringArray()
	for view in _all_views():
		if view.document != null and not _is_doc_path(view.document.path):
			open_paths.append(view.document.path)
	var active := _active_group.active_view.document.path if _active_group.active_view != null and _active_group.active_view.document != null else ""
	if _is_doc_path(active):
		active = ""
	var carets: Dictionary = {}
	for path in _carets:
		if not _is_doc_path(path):
			carets[path] = _carets[path]
	_session.save(_capture_layout(), open_paths, active, carets)

func _start_session_autosave() -> void:
	var timer := Timer.new()
	timer.wait_time = 4.0
	timer.autostart = true
	timer.timeout.connect(_save_session)
	add_child(timer)

# --- Shortcuts --------------------------------------------------------------

## Mouse-button shortcuts (Mouse 4/5) never reach _shortcut_input — Godot only routes
## InputEventKey/InputEventShortcut there. _input fires before GUI dispatch too, so a bound mouse
## button still takes priority over whatever's focused, mirroring _shortcut_input's role for keys.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed:
		return
	var action := _shortcuts.match_action(mouse)
	if action == &"":
		return
	_dispatch_shortcut(action)
	get_viewport().set_input_as_handled()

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
	# Double-tap Ctrl (no other key between) toggles the line/block comment — a gesture the packed-
	# keycode registry can't express, so it lives here (gated by `editor/double_ctrl_comment`).
	if _detect_double_ctrl(key):
		_toggle_comment_active()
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
		ShortcutActions.REOPEN_CLOSED_TAB:
			_reopen_closed_tab()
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
			_problems_auto = false  # manual toggle opts out of auto-hide
		ShortcutActions.QUICK_FIX:
			_apply_quick_fix()
		ShortcutActions.SCAN_PROJECT:
			_scan_runner.start()
		ShortcutActions.TOGGLE_DOCS:
			_toggle_docs()
		ShortcutActions.TOGGLE_STRENUM:
			_toggle_strenum_panel()
		ShortcutActions.TOGGLE_COMMENT:
			_toggle_comment_active()
		ShortcutActions.NAVIGATE_BACK:
			_jump_to_history(true)
		ShortcutActions.NAVIGATE_FORWARD:
			_jump_to_history(false)
		ShortcutActions.MOVE_LINE_UP:
			_move_lines_active(LineMover.UP)
		ShortcutActions.MOVE_LINE_DOWN:
			_move_lines_active(LineMover.DOWN)

## Returns true on the second of two quick lone-Ctrl taps (the double-Ctrl comment gesture). Any
## non-Ctrl key — including a Ctrl+<key> combo — breaks the chord so real shortcuts aren't eaten.
func _detect_double_ctrl(key: InputEventKey) -> bool:
	if not Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DOUBLE_CTRL_COMMENT, true):
		return false
	var lone_ctrl := key.keycode == KEY_CTRL and not key.shift_pressed and not key.alt_pressed and not key.meta_pressed
	if not lone_ctrl:
		_last_ctrl_tap_ms = 0
		return false
	var now := Time.get_ticks_msec()
	if _last_ctrl_tap_ms != 0 and now - _last_ctrl_tap_ms <= _DOUBLE_CTRL_WINDOW_MS:
		_last_ctrl_tap_ms = 0
		return true
	_last_ctrl_tap_ms = now
	return false

func _toggle_comment_active() -> void:
	if _active_group.active_view != null:
		_active_group.active_view.toggle_comment()

func _move_lines_active(direction: int) -> void:
	if _active_group.active_view != null:
		_active_group.active_view.move_lines(direction)

## Ctrl+.: the context action. Collects every fix available at the caret (lint auto-fixes for the
## line + match-case fill) and applies it directly when there's exactly one, or pops a menu when
## several apply (e.g. an untyped decl offers both ':=' and an explicit type).
func _apply_quick_fix() -> void:
	if _active_group.active_view == null:
		return
	var options := _collect_quick_fixes(_active_group.active_view.get_caret_line())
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
	var src := _active_group.active_view.get_line(line)
	var signal_fix := QuickFix.signal_fix(src)
	if not signal_fix.is_empty():
		options.append(_line_fix(line, "Reference the signal directly", signal_fix))
	var sname_fix := QuickFix.stringname_fix(src)
	if not sname_fix.is_empty():
		options.append(_line_fix(line, "Convert to StringName (&\"…\")", sname_fix))
	var infer_fix := QuickFix.to_inferred_assign(src)
	if not infer_fix.is_empty():
		options.append(_line_fix(line, "Use ':=' inference", infer_fix))
	var typed_fix := _engine.rewrite_untyped_declaration(_active_group.active_view.text, src)
	if not typed_fix.is_empty():
		options.append(_line_fix(line, "Add explicit type", typed_fix))
	var header := _engine.match_header_line(_active_group.active_view.text, line)
	if header >= 0 and not _engine.match_case_values(_active_group.active_view.text, header).is_empty():
		options.append(QuickFixOption.new("Fill missing match cases", _fill_match_cases.bind(line)))
	return options

## Wraps a whole-line rewrite as a menu option (reads captured values only — safe lambda capture).
func _line_fix(line: int, label: String, new_text: String) -> QuickFixOption:
	return QuickFixOption.new(label, func() -> void:
		_active_group.active_view.apply_quick_fix(line, new_text)
		DebugLog.line("[quickfix] %s (line %d)" % [label, line]))

func _show_quick_fix_menu(options: Array[QuickFixOption]) -> void:
	_quick_fix_options = options
	var labels := PackedStringArray()
	for option in options:
		labels.append(option.label)
	var caret: Vector2 = _active_group.active_view.get_global_transform() * _active_group.active_view.get_caret_draw_pos()
	_quick_fix_menu.show_options(labels, Vector2i(caret) + Vector2i(0, int(_active_group.active_view.get_line_height())))

func _on_quick_fix_chosen(index: int) -> void:
	if index >= 0 and index < _quick_fix_options.size():
		_quick_fix_options[index].apply.call()

## Ctrl+Shift+B finished (or was cancelled): clear the progress label and surface the results panel
## (opens even when clean so the user gets explicit "No problems" feedback).
func _on_scan_finished() -> void:
	_status_bar.set_scan_progress(0, 0)
	_problems_panel.show_diagnostics(_diagnostics.all_diagnostics())
	_problems_panel.open()
	_problems_auto = false  # an explicit scan keeps the panel up (no auto-hide)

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

## Lays out the editor-group tree and the docs panel within the shared dock host. Hidden → tree fills;
## overlay → docs covers the tree; right/down → tree shrinks and the panel takes the freed side.
func _apply_docs_layout() -> void:
	if _tree == null or _docs_overlay == null:
		return
	var tree_root := _tree.holder()
	if not _docs_overlay.visible:
		_set_anchors(tree_root, 0.0, 0.0, 1.0, 1.0)
		return
	match _docs_mode:
		DocsOverlay.Dock.RIGHT:
			_set_anchors(tree_root, 0.0, 0.0, _DOCS_DOCK_RATIO, 1.0)
			_set_anchors(_docs_overlay, _DOCS_DOCK_RATIO, 0.0, 1.0, 1.0)
		DocsOverlay.Dock.DOWN:
			_set_anchors(tree_root, 0.0, 0.0, 1.0, _DOCS_DOCK_RATIO)
			_set_anchors(_docs_overlay, 0.0, _DOCS_DOCK_RATIO, 1.0, 1.0)
		_:  # OVERLAY
			_set_anchors(tree_root, 0.0, 0.0, 1.0, 1.0)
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
	var header := _engine.match_header_line(_active_group.active_view.text, caret_line)
	if header < 0:
		return
	var values := _engine.match_case_values(_active_group.active_view.text, header)
	if values.is_empty():
		return
	var result := MatchFill.fill(_active_group.active_view.text, header, values)
	if result.is_empty():
		return
	var new_text: String = result.text
	var new_caret: int = result.caret_line
	_active_group.active_view.set_document_text(new_text, new_caret, 0)
	DebugLog.line("[match-fill] header %d, %d value(s)" % [header, values.size()])

func _open_settings() -> void:
	if _tree.has_path(SETTINGS_PATH):
		_focus_path(SETTINGS_PATH)
	else:
		_active_group.store.open(SETTINGS_PATH, "")

## F12: jump to the declaration of the symbol under the caret (opens its file if needed). When the
## symbol has no project source (an engine class/member) it opens that class's documentation tab,
## mirroring the stock Godot editor's "go to" on a native type.
func _go_to_definition() -> void:
	var view := _active_group.active_view
	if view != null and view.document != null:
		_go_to_definition_at(view.get_caret_line(), view.get_caret_column(), view)

## Jumps to the definition of the symbol at (line, column) in `view` — project source first, else the
## engine doc tab. Shared by F12 (caret position) and Ctrl-click (mouse position).
func _go_to_definition_at(line: int, column: int, view: CodeEditorView) -> void:
	if view.document == null:
		return
	var loc := _engine.locate_definition(view.text, view.document.path, line, column)
	if not loc.is_empty():
		# A strenum definition opens in the dedicated panel (not the main editor), per the strenum model.
		if _engine.is_strenum_path(loc.path):
			_reveal_strenum(loc.path)
			var sview := _view_anywhere(loc.path)
			if sview != null:
				sview.set_caret_line(clampi(loc.line, 0, maxi(0, sview.get_line_count() - 1)))
				sview.set_caret_column(0)
			return
		_focus_location(loc.path, loc.line)
		return
	var native := _engine.native_symbol_at(view.text, view.document.path, line, column)
	if not native.is_empty():
		_open_doc_tab(native.cls, native.member)
	else:
		DebugLog.line("[go-to] no definition under caret")

## Ctrl-hover linkability: true when the symbol at (line, column) resolves to a project definition or an
## engine doc target — the view underlines it and a Ctrl-click then routes to `_go_to_definition_at`.
func _link_target_at(line: int, column: int, view: CodeEditorView) -> bool:
	if view.document == null:
		return false
	if not _engine.locate_definition(view.text, view.document.path, line, column).is_empty():
		return true
	return not _engine.native_symbol_at(view.text, view.document.path, line, column).is_empty()

## Opens (or focuses) the read-only documentation tab for `cls` (engine class, builtin type, or a
## @global doc). Rendered as rich text from the bundled Godot doc XML (full prose).
func _open_doc_tab(cls: String, _member: String) -> void:
	if not DocXmlSource.has(cls):
		DebugLog.line("[doc] no documentation for '%s'" % cls)
		return
	var doc_path := DOC_SCHEME + cls
	if _tree.has_path(doc_path):
		_focus_path(doc_path)
	else:
		_active_group.store.open(doc_path, DocPageRender.render(DocXmlSource.page(cls)))
	DebugLog.line("[doc] open %s" % cls)

## F2: rename the symbol under the caret. A project `class_name` (global, unique) renames
## across all files; anything else renames within the current file only (avoids clobbering
## same-named members in unrelated classes — a full semantic rename needs a real parser).
func _rename_symbol() -> void:
	if _active_group.active_view == null or _active_group.active_view.document == null:
		return
	var symbol := _engine.symbol_at(_active_group.active_view.text, _active_group.active_view.get_caret_line(), _active_group.active_view.get_caret_column())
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
	elif _active_group.active_view != null:
		var renamed := TextSearch.replace_all(_active_group.active_view.text, _rename_old, new_name, true, true)
		_active_group.active_view.set_document_text(renamed, _active_group.active_view.get_caret_line(), _active_group.active_view.get_caret_column())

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
		var view := _view_anywhere(path)
		if view != null:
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

## Opens (or focuses) `path` and places the caret at `line` (used by F12 + project search + problems).
func _focus_location(path: String, line: int) -> void:
	# Explicit navigation: record the origin (where the jump was triggered) and the destination as two
	# history entries, suppressing the noisy intermediate cursor events of the jump itself.
	var origin := _active_group.active_view
	if origin != null and origin.document != null and not _is_doc_path(origin.document.path):
		_nav.record(origin.document.path, Vector2i(origin.get_caret_line(), origin.get_caret_column()))
	_nav.set_suppressed(true)
	if not _tree.has_path(path):
		_open_new_tab(path)
	else:
		_focus_path(path)
	var view := _view_anywhere(path)
	var landed := line
	if view != null:
		landed = clampi(line, 0, maxi(0, view.get_line_count() - 1))
		view.set_caret_line(landed)
		view.set_caret_column(0)
		view.center_viewport_to_caret()
		view.grab_focus()
		DebugLog.line("[focus] %s:%d" % [path, line])
	_nav.set_suppressed(false)
	if not _is_doc_path(path):
		_nav.record(path, Vector2i(landed, 0))

## Navigate Back/Forward: pops the tracker's history in `go_back`'s direction (it pushes the current
## location onto the opposite stack) and jumps to the result — focusing whichever panel holds the
## target (cross-panel), or opening it in the active panel if not open anywhere. No-op when that
## direction is empty. Suppresses recording so the resulting cursor events don't re-record the jump.
func _jump_to_history(go_back: bool) -> void:
	var point: FocusPoint = _nav.back() if go_back else _nav.forward()
	if point == null or point.path.is_empty():
		return
	_nav.set_suppressed(true)
	if not _tree.has_path(point.path):
		_open_new_tab(point.path)
	else:
		_focus_path(point.path)
	var view := _view_anywhere(point.path)
	if view != null:
		view.set_caret_line(clampi(point.caret.x, 0, maxi(0, view.get_line_count() - 1)))
		view.set_caret_column(point.caret.y)
		view.center_viewport_to_caret()
		view.grab_focus()
		_carets[point.path] = point.caret
	_nav.set_suppressed(false)

## Applies the settings that affect already-built UI live (toggles read on demand
## elsewhere need no action here).
func _on_setting_changed(section: StringName, key: StringName) -> void:
	if section == SettingsKeys.SECTION_DEBUG and key == SettingsKeys.LOG_ENABLED:
		DebugLog.set_enabled(Settings.get_bool(SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true))
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.FONT_SIZE:
		_apply_theme()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.TAB_SIZE:
		var new_tab_size := _tab_size()
		for view in _all_views():
			view.indent_size = new_tab_size
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.HIDE_PRIVATE_MEMBERS:
		_engine.hide_private_members = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.HIDE_PRIVATE_MEMBERS, true)
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.OVERRIDE_COMPLETION:
		_engine.offer_override_completions = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.OVERRIDE_COMPLETION, true)
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.POSTFIX_COMPLETION:
		_engine.offer_postfix_completions = Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.POSTFIX_COMPLETION, true)
	elif section == SettingsKeys.SECTION_EDITOR and (key == SettingsKeys.HIGHLIGHT_CURRENT_LINE or key == SettingsKeys.LINE_COMMENT_BUTTON or key == SettingsKeys.DOC_COMMENT_PREVIEW or key == SettingsKeys.INLAY_TYPE_HINTS):
		for view in _all_views():
			view.refresh_line_decorations()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.DIAGNOSTICS_ENABLED:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, true):
			if _active_group.active_view != null and _active_group.active_view.document != null:
				_diagnostics.check(_active_group.active_view.document.path)
		else:
			_diagnostics.clear_compiler()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.LINT_WARNINGS:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.LINT_WARNINGS, true):
			if _active_group.active_view != null and _active_group.active_view.document != null:
				_diagnostics.request_lint(_active_group.active_view.document.path, _active_group.active_view.document.text)
		else:
			_diagnostics.clear_lints()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.TRAITS_ENABLED:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.TRAITS_ENABLED, true):
			if _active_group.active_view != null and _active_group.active_view.document != null:
				_diagnostics.request_lint(_active_group.active_view.document.path, _active_group.active_view.document.text)
		else:
			_diagnostics.clear_traits()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.SHADOW_ERRORS:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.SHADOW_ERRORS, true):
			if _active_group.active_view != null and _active_group.active_view.document != null:
				_diagnostics.request_lint(_active_group.active_view.document.path, _active_group.active_view.document.text)
		else:
			_diagnostics.clear_shadow()
	elif section == SettingsKeys.SECTION_EDITOR and key == SettingsKeys.DUPLICATE_MEMBERS:
		if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DUPLICATE_MEMBERS, true):
			if _active_group.active_view != null and _active_group.active_view.document != null:
				_diagnostics.request_lint(_active_group.active_view.document.path, _active_group.active_view.document.text)
		else:
			_diagnostics.clear_duplicate()

func _close_active() -> void:
	if _active_group.active_view != null and _active_group.active_view.document != null:
		var path := _active_group.active_view.document.path
		_record_closed(path)
		_active_group.store.close(path)

## Tracks a user-initiated tab close for Ctrl+Shift+T. Skipped for synthetic tabs (doc pages,
## settings — no file to reopen) and deliberately not called for moves between groups (_move_doc)
## or preview-tab replacement (_open_preview) — neither is a "close" Reopen Closed Tab should undo.
func _record_closed(path: String) -> void:
	if _is_synthetic_path(path):
		return
	_closed_tabs.record(path, _carets.get(path, Vector2i.ZERO))

## Ctrl+Shift+T: reopens the most recently closed tab (skipping any already open elsewhere),
## restoring its last-known caret position.
func _reopen_closed_tab() -> void:
	var path := _closed_tabs.pop_next(_tree.has_path)
	if path.is_empty():
		return
	var caret := _closed_tabs.caret_of(path)
	_closed_tabs.forget(path)
	_open_path(path)
	var view := _view_anywhere(path)
	if view != null:
		view.set_caret_line(caret.x)
		view.set_caret_column(caret.y)
		_carets[path] = caret

func _tab_size() -> int:
	return Settings.get_int(SettingsKeys.SECTION_EDITOR, SettingsKeys.TAB_SIZE, DEFAULT_TAB_SIZE)
