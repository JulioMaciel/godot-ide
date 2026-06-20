extends "res://tests/framework/node_test_case.gd"
## Covers ColorPickerDialog's signal routing — the contract the live-preview feature relies on:
## live `preview` as the colour changes, `picked` only on Apply, and `cancelled` on EVERY other
## close route (Cancel button, Esc, titlebar X, click-outside — all funneled through hide()).

# Signal flags must be members (GDScript lambdas capture locals by value), captured via self.
var _got_preview := false
var _preview_color := Color.BLACK
var _got_picked := false
var _got_cancelled := false


func before_test() -> void:
	super.before_test()
	_got_preview = false
	_preview_color = Color.BLACK
	_got_picked = false
	_got_cancelled = false


func _make_dialog() -> ColorPickerDialog:
	var d := ColorPickerDialog.new()
	_mount(d)
	d.preview.connect(func(c: Color) -> void: _got_preview = true; _preview_color = c)
	d.picked.connect(func(_c: Color) -> void: _got_picked = true)
	d.cancelled.connect(func() -> void: _got_cancelled = true)
	return d


func test_picker_change_emits_preview() -> void:
	var d := _make_dialog()
	d.open("Syntax Colour", "type 'int'", Color.RED)
	d._picker.color_changed.emit(Color.GREEN)
	assert_true(_got_preview)
	assert_eq(_preview_color, Color.GREEN)


func test_hide_without_apply_emits_cancelled() -> void:
	# Cancel button / Esc / X / click-outside all reduce to hide() — must roll back via `cancelled`.
	var d := _make_dialog()
	d.open("Syntax Colour", "type 'int'", Color.RED)
	d.hide()
	assert_true(_got_cancelled)
	assert_false(_got_picked)


func test_apply_emits_picked_not_cancelled() -> void:
	var d := _make_dialog()
	d.open("Syntax Colour", "type 'int'", Color.RED)
	d._apply()
	assert_true(_got_picked)
	assert_false(_got_cancelled)


func test_open_does_not_emit_cancelled() -> void:
	# Becoming visible must not be mistaken for a close.
	var d := _make_dialog()
	d.open("Syntax Colour", "type 'int'", Color.RED)
	assert_false(_got_cancelled)
