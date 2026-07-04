extends "res://tests/framework/node_test_case.gd"
## e2e for the REAL `_gui_input` dispatcher in `ui/code_editor_view.gd` — the single Enter/Tab/Dot
## key-handling chain every sugar/completion feature funnels through. Unlike `completion_e2e_test.gd`
## (which calls `_try_commit_postfix()`/`_try_commit_override()` directly), these tests construct a
## real `InputEventKey` and drive it through `view._gui_input(event)`, so the actual if/elif priority
## ladder (postfix/override commit vs. the Enter/Tab sugar family vs. native CodeEdit fallback) is
## what's under test, not the individual helper functions in isolation.
##
## NOTE on "popup open but nothing selected": empirically (probed via a headless CodeEdit), this
## Godot build's `update_code_completion_options(true)` either auto-selects index 0 for any matching
## option or filters the list to empty — there is no reachable state with options present and
## `get_code_completion_selected_index() < 0`. So instead of chasing that state, the tests below pin
## the real, reachable invariant: whenever an ORDINARY completion is auto-selected (idx >= 0), the
## Enter/Tab sugar family must NOT fire (see the two `_does_not_fire_..._when_ordinary_completion_is_selected`
## tests) — Chain B's `idx < 0` guard is what enforces this.


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://x.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func _key(keycode: Key, unicode: int = 0) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ev.unicode = unicode
	return ev


func _select_by_display(view: CodeEditorView, display_text: String) -> void:
	var options: Array = view.get_code_completion_options()
	for i in options.size():
		if options[i]["display_text"] == display_text:
			view.set_code_completion_selected_index(i)
			return
	fail("no completion option with display_text %s" % display_text)


func _fake_enum_keys(_text: String, _key_type: String) -> PackedStringArray:
	return PackedStringArray(["GE.a"])


# --- Chain A (postfix/override commit) via the real dispatcher --------------

func test_enter_commits_selected_postfix_completion_via_gui_input() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("velocity.if")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(0)
	view.set_caret_column(11)
	view.request_code_completion(true)

	_select_by_display(view, "if" + PostfixTemplate.DISPLAY_SUFFIX)
	view._gui_input(_key(KEY_ENTER))
	assert_eq(view.text, "if velocity:")


func test_tab_commits_selected_postfix_completion_via_gui_input() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("velocity.if")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(0)
	view.set_caret_column(11)
	view.request_code_completion(true)

	_select_by_display(view, "if" + PostfixTemplate.DISPLAY_SUFFIX)
	view._gui_input(_key(KEY_TAB))
	assert_eq(view.text, "if velocity:")


func test_enter_commits_selected_override_stub_via_gui_input() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("extends Node\n_re")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(1)
	view.set_caret_column(3)
	view.request_code_completion(true)

	_select_by_display(view, "_ready")
	view._gui_input(_key(KEY_ENTER))
	assert_eq(view.text, "extends Node\nfunc _ready() -> void:\n\tpass")


func test_tab_commits_selected_override_stub_via_gui_input() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("extends Node\n_re")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(1)
	view.set_caret_column(3)
	view.request_code_completion(true)

	_select_by_display(view, "_ready")
	view._gui_input(_key(KEY_TAB))
	assert_eq(view.text, "extends Node\nfunc _ready() -> void:\n\tpass")


# --- Dot accept-and-continue (regression guard; must keep working) ----------

func test_dot_key_confirms_selected_completion_and_inserts_dot() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("func helper():\n\tpass\nhe")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(2)
	view.set_caret_column(2)
	view.request_code_completion(true)

	_select_by_display(view, "helper")
	view._gui_input(_key(KEY_PERIOD, 46))
	assert_eq(view.text, "func helper():\n\tpass\nhelper.")


# --- Chain B (Enter/Tab sugar family) via the real dispatcher ----------------

func test_enter_triggers_var_value_sugar_via_gui_input() -> void:
	var view := _make_view("var n 9")
	view.set_caret_line(0)
	view.set_caret_column(7)
	view._gui_input(_key(KEY_ENTER))
	assert_eq(view.get_line(0), "var n: int = 9")
	assert_eq(view.get_line_count(), 2)


func test_tab_triggers_var_value_sugar_via_gui_input() -> void:
	# The primary new-feature test: Tab now gets the same sugar family Enter already had.
	var view := _make_view("var n 9")
	view.set_caret_line(0)
	view.set_caret_column(7)
	view._gui_input(_key(KEY_TAB))
	assert_eq(view.get_line(0), "var n: int = 9")
	assert_eq(view.get_line_count(), 2)


func test_tab_triggers_dict_key_scaffold_via_gui_input() -> void:
	var view := _make_view("var stats: Dictionary[GE, int] = {}")
	view.set_enum_key_provider(_fake_enum_keys)
	view.set_caret_line(0)
	view.set_caret_column(34)  # right after the opening "{"
	view._gui_input(_key(KEY_TAB))
	assert_eq(view.get_line_count(), 3)
	assert_eq(view.get_line(0), "var stats: Dictionary[GE, int] = {")
	assert_eq(view.get_line(1), "\tGE.")
	assert_eq(view.get_line(2), "}")


func test_tab_triggers_force_return_type_via_gui_input() -> void:
	var view := _make_view("func foo():")
	view.set_caret_line(0)
	view.set_caret_column(11)  # end of the bare header
	view._gui_input(_key(KEY_TAB))
	assert_eq(view.get_line(0), "func foo() -> void:")
	assert_eq(view.get_line(1), "\t")
	assert_eq(view.get_line_count(), 2)


func test_enter_triggers_strenum_expand_via_gui_input() -> void:
	var view := _make_view("strenum Quality: common, rare")
	view.set_caret_line(0)
	view.set_caret_column(0)
	view._gui_input(_key(KEY_ENTER))
	assert_eq(view.get_line_count(), 1)
	assert_eq(view.get_line(0), "")


# --- Chain B must yield to an already-selected ordinary completion ----------

func test_enter_does_not_fire_var_value_sugar_when_ordinary_completion_is_selected() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("func trueish():\n\tpass\nvar n t")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(2)
	view.set_caret_column(7)  # after "var n t"
	view.request_code_completion(true)
	assert_true(view.get_code_completion_selected_index() >= 0)  # sanity: a real match got auto-selected

	view._gui_input(_key(KEY_ENTER))
	assert_false(view.get_line(2).contains("bool = true"))  # VarValueSugar's rewrite must not have fired


func test_tab_does_not_fire_var_value_sugar_when_ordinary_completion_is_selected() -> void:
	var engine := CompletionEngine.new()
	var controller := CompletionController.new(engine)
	var view := _make_view("func trueish():\n\tpass\nvar n t")
	view.completion_requested.connect(controller.on_completion_requested.bind(view))
	view.set_caret_line(2)
	view.set_caret_column(7)
	view.request_code_completion(true)
	assert_true(view.get_code_completion_selected_index() >= 0)

	view._gui_input(_key(KEY_TAB))
	assert_false(view.get_line(2).contains("bool = true"))
