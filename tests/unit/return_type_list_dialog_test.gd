extends "res://tests/framework/node_test_case.gd"
## Regression guard for the return-type customization dialog. The bug: it used `wrap_controls`, so the
## Window grew to its content's minimum size, stretched past the screen, and centered with the toolbar
## (top) + footer (bottom) off-screen — the user saw only the type list. This pins the fix (no
## wrap_controls) and confirms the editor actually builds its Tree + toolbar/footer buttons.


func test_dialog_builds_toolbar_and_does_not_wrap_controls() -> void:
	var dialog := ReturnTypeListDialog.new()
	_mount(dialog)  # runs _ready, building the UI
	# Must not wrap to content size (that pushes the buttons off-screen).
	assert_false(dialog.wrap_controls)
	# The editor built its tree and a full toolbar + footer of buttons (MenuButton ⊂ Button).
	assert_not_empty(dialog.find_children("*", "Tree", true, false))
	assert_gt(dialog.find_children("*", "Button", true, false).size(), 4)
