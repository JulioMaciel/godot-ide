class_name DocPageView
extends PanelContainer
## A read-only documentation tab: a scrolling RichTextLabel that renders the BBCode produced by
## DocPageRender for one engine class / builtin / global. Lives in an EditorGroup's editor-host
## alongside the CodeEditorViews (tracked separately, in `doc_views`). Presentation only — it holds
## the rendered text its EditorDocument carries and never edits anything.

signal focus_taken

const _DEFAULT_FONT_SIZE := 15

var _label: RichTextLabel
var _pending_bbcode: String = ""  # set if display() runs before _ready built the label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.PANEL
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	style.set_content_margin_all(14)
	add_theme_stylebox_override(&"panel", style)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.selection_enabled = true
	_label.focus_mode = Control.FOCUS_CLICK
	_label.scroll_active = true
	_label.fit_content = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label.add_theme_color_override(&"default_color", ThemeProvider.FG)
	_label.add_theme_font_size_override(&"normal_font_size", _font_size())
	_label.focus_entered.connect(func() -> void: focus_taken.emit())
	add_child(_label)
	if not _pending_bbcode.is_empty():
		_label.text = _pending_bbcode
		_pending_bbcode = ""

## Sets the rendered BBCode (the EditorDocument's text is the page BBCode).
func display(bbcode: String) -> void:
	if _label == null:  # display() called before _ready built the label — apply it then
		_pending_bbcode = bbcode
		return
	_label.text = bbcode
	_label.scroll_to_line(0)

func _font_size() -> int:
	return Settings.get_int(SettingsKeys.SECTION_EDITOR, SettingsKeys.FONT_SIZE, _DEFAULT_FONT_SIZE)
