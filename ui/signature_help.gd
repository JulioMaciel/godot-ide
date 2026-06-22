class_name SignatureHelp
extends PanelContainer
## Floating, non-interactive parameter hint shown while the caret is inside a call's argument list. The
## active parameter is highlighted (SignatureLabel). It never takes focus or eats input (so typing keeps
## flowing); the shell drives show_for / hide_help on caret moves and edits, and positions it above the
## caret. `top_level` keeps its placement in global canvas coords, independent of the shell's layout.

var _label: RichTextLabel

func _init() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = ThemeProvider.SURFACE
	style.border_color = ThemeProvider.OVERLAY
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	style.set_corner_radius_all(4)
	add_theme_stylebox_override(&"panel", style)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.add_theme_color_override(&"default_color", ThemeProvider.FG)
	add_child(_label)

## Shows the signature for `sig` floating just above `caret_global` (the caret's top-left, global canvas
## coords). Drops below the caret line when there isn't room above (near the top of the editor).
func show_for(sig: Dictionary, caret_global: Vector2) -> void:
	_label.text = SignatureLabel.render(sig)
	visible = true
	reset_size()
	var y := caret_global.y - size.y - 4.0
	if y < 0.0:
		y = caret_global.y + 22.0
	global_position = Vector2(caret_global.x, y)

func hide_help() -> void:
	visible = false
