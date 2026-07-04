class_name SettingsView
extends PanelContainer
## Settings & shortcuts tab content (dark). Toggles/numbers write to the `Settings` autoload;
## shortcut rows go through a ShortcutRegistry. Presentation only — it persists values and lets
## the shell react to Settings.settings_changed for live theme/tab updates. Hosted as a synthetic
## tab (godot-settings://Settings) in an EditorGroup's editor_host, same shape as DocPageView.

## Emitted when the user clicks "Customize return-type list…"; the shell opens the editor dialog.
signal customize_return_types_requested
## Emitted on click/interaction so the shell can mark this tab's group active.
signal focus_taken

var _registry: ShortcutRegistry
var _capture_buttons: Dictionary[StringName, ShortcutCaptureButton] = {}

## Called by the shell right after add_child(): supplies the registry and builds the UI.
func setup(registry: ShortcutRegistry) -> void:
	_registry = registry
	_registry.binding_changed.connect(_on_binding_changed)
	_build()

# --- Construction -----------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_gui_input)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = ThemeProvider.SURFACE
	add_theme_stylebox_override(&"panel", panel_style)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 6)
	scroll.add_child(vbox)

	_add_header(vbox, "Editor")
	_add_toggle(vbox, "Autocomplete", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTOCOMPLETE_ENABLED, true)
	_add_toggle(vbox, "Auto-save", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SAVE, true)
	_add_toggle(vbox, "Auto type by value", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_TYPE_BY_VALUE, true)
	_add_toggle(vbox, "Inlay type hints (var x := …)", SettingsKeys.SECTION_EDITOR, SettingsKeys.INLAY_TYPE_HINTS, true)
	_add_toggle(vbox, "Signature help (params in calls)", SettingsKeys.SECTION_EDITOR, SettingsKeys.SIGNATURE_HELP, true)
	_add_toggle(vbox, "Hide private members", SettingsKeys.SECTION_EDITOR, SettingsKeys.HIDE_PRIVATE_MEMBERS, true)
	_add_toggle(vbox, "Override-method completion (_ready…)", SettingsKeys.SECTION_EDITOR, SettingsKeys.OVERRIDE_COMPLETION, true)
	_add_toggle(vbox, "Postfix completion (expr.if→if expr)", SettingsKeys.SECTION_EDITOR, SettingsKeys.POSTFIX_COMPLETION, true)
	_add_toggle(vbox, "Auto-spacing (settle)", SettingsKeys.SECTION_EDITOR, SettingsKeys.AUTO_SPACE, true)
	_add_toggle(vbox, "Quick symbols (line start)", SettingsKeys.SECTION_EDITOR, SettingsKeys.QUICK_SYMBOLS, false)
	_add_toggle(vbox, "Input shifting (&& ||)", SettingsKeys.SECTION_EDITOR, SettingsKeys.INPUT_SHIFTING, false)
	_add_toggle(vbox, "New-line keyword sugar (v→var)", SettingsKeys.SECTION_EDITOR, SettingsKeys.NEWLINE_SUGAR, true)
	_add_toggle(vbox, "Var value sugar (var x 9→typed)", SettingsKeys.SECTION_EDITOR, SettingsKeys.VAR_VALUE_SUGAR, true)
	_add_toggle(vbox, "Force return type (→ void default)", SettingsKeys.SECTION_EDITOR, SettingsKeys.FORCE_RETURN_TYPE, true)
	_add_button(vbox, "Return-type picker list", "Customize…", func() -> void: customize_return_types_requested.emit())
	_add_toggle(vbox, "Highlight current line", SettingsKeys.SECTION_EDITOR, SettingsKeys.HIGHLIGHT_CURRENT_LINE, true)
	_add_toggle(vbox, "Line comment button", SettingsKeys.SECTION_EDITOR, SettingsKeys.LINE_COMMENT_BUTTON, true)
	_add_toggle(vbox, "Doc comment preview (## rich text)", SettingsKeys.SECTION_EDITOR, SettingsKeys.DOC_COMMENT_PREVIEW, true)
	_add_toggle(vbox, "Double-Ctrl toggles comment", SettingsKeys.SECTION_EDITOR, SettingsKeys.DOUBLE_CTRL_COMMENT, true)
	_add_toggle(vbox, "Traits (#t import + sync)", SettingsKeys.SECTION_EDITOR, SettingsKeys.TRAITS_ENABLED, true)
	_add_number(vbox, "Font size", SettingsKeys.SECTION_EDITOR, SettingsKeys.FONT_SIZE, 15, 8, 40)
	_add_toggle(vbox, "Contextual ligatures (code font)", SettingsKeys.SECTION_EDITOR, SettingsKeys.CONTEXTUAL_LIGATURES, true)
	_add_number(vbox, "Tab size", SettingsKeys.SECTION_EDITOR, SettingsKeys.TAB_SIZE, 4, 1, 8)

	_add_header(vbox, "Diagnostics")
	_add_toggle(vbox, "Live error checking", SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, true)
	_add_toggle(vbox, "Lint warnings (project rules)", SettingsKeys.SECTION_EDITOR, SettingsKeys.LINT_WARNINGS, true)
	_add_toggle(vbox, "Shadowed Godot names (error)", SettingsKeys.SECTION_EDITOR, SettingsKeys.SHADOW_ERRORS, true)
	_add_toggle(vbox, "Duplicate class members (error)", SettingsKeys.SECTION_EDITOR, SettingsKeys.DUPLICATE_MEMBERS, true)
	_add_toggle(vbox, "Debug logging", SettingsKeys.SECTION_DEBUG, SettingsKeys.LOG_ENABLED, true)

	_add_header(vbox, "Shortcuts")
	for action: StringName in ShortcutDefaults.ordered_actions():
		_add_shortcut_row(vbox, action)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		focus_taken.emit()

# --- Row builders -----------------------------------------------------------

func _add_header(parent: Control, text: String) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	parent.add_child(spacer)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", ThemeProvider.ACCENT)
	parent.add_child(label)
	var rule := HSeparator.new()
	parent.add_child(rule)

func _add_toggle(parent: Control, label: String, section: StringName, key: StringName, default_value: bool) -> void:
	parent.add_child(SettingsToggleRow.new(label, section, key, default_value))

func _add_number(parent: Control, label: String, section: StringName, key: StringName, default_value: int, min_value: int, max_value: int) -> void:
	var row := _row(label)
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = 1
	spin.value = Settings.get_int(section, key, default_value)
	spin.value_changed.connect(func(v: float) -> void: Settings.set_int(section, key, int(v)))
	row.add_child(spin)
	parent.add_child(row)

## A row whose trailing control is a push button (e.g. "open a sub-editor").
func _add_button(parent: Control, label: String, button_text: String, on_pressed: Callable) -> void:
	var row := _row(label)
	var button := Button.new()
	button.text = button_text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	row.add_child(button)
	parent.add_child(row)

func _add_shortcut_row(parent: Control, action: StringName) -> void:
	var row := _row(ShortcutDefaults.label_of(action))
	var capture := ShortcutCaptureButton.new()
	capture.custom_minimum_size = Vector2(150, 0)
	capture.set_display(_registry.display_of(action))
	capture.captured.connect(func(packed: int) -> void: _registry.rebind(action, packed))
	row.add_child(capture)
	_capture_buttons[action] = capture
	var reset := Button.new()
	reset.text = "Reset"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void: _registry.reset(action))
	row.add_child(reset)
	parent.add_child(row)

## A horizontal row whose leading label keeps a fixed column width (matching
## SettingsToggleRow) so its trailing control sits close to the label instead of at
## the far edge of the panel.
func _row(label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := Label.new()
	text.text = label
	text.add_theme_color_override(&"font_color", ThemeProvider.FG)
	text.custom_minimum_size = Vector2(SettingsToggleRow.LABEL_MIN_WIDTH, 0)
	row.add_child(text)
	return row

# --- Reactions --------------------------------------------------------------

func _on_binding_changed(action: StringName) -> void:
	if _capture_buttons.has(action):
		_capture_buttons[action].set_display(_registry.display_of(action))
