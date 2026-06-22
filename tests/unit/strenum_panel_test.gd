extends "res://tests/framework/node_test_case.gd"
## Covers StrenumPanel (the dedicated, hideable strenum dock) and the in-strip reorder mode its tab
## strip uses. The panel is presentation only — visibility + a collapse-to-header state; reorder is
## driven through TabStrip.apply_reorder (the same sync path a drag-drop uses), per the headless-drag
## caveats in CLAUDE.md.

var _last_order: Array[String] = []


func test_panel_starts_hidden_and_toggles() -> void:
	var panel: StrenumPanel = _mount(StrenumPanel.new())
	assert_false(panel.is_open())
	panel.open()
	assert_true(panel.is_open())
	panel.toggle()
	assert_false(panel.is_open())


func test_collapse_hides_body_but_keeps_panel_visible() -> void:
	var panel: StrenumPanel = _mount(StrenumPanel.new())
	panel.open()
	panel.set_collapsed(true)
	assert_true(panel.is_collapsed())
	assert_true(panel.visible)        # the panel (its header) stays on screen
	assert_false(panel._body.visible) # only the editor body is hidden
	panel.set_collapsed(false)
	assert_false(panel.is_collapsed())
	assert_true(panel._body.visible)


func test_mount_hosts_a_group() -> void:
	var panel: StrenumPanel = _mount(StrenumPanel.new())
	var group := EditorGroup.new()
	panel.mount(group)
	assert_eq(group.get_parent(), panel._body)


func test_reorderable_strip_keeps_paths_in_sync_and_emits() -> void:
	var strip: TabStrip = _mount(TabStrip.new())
	strip.set_reorderable(true)
	strip.tabs_reordered.connect(func(order: Array[String]) -> void: _last_order = order)
	strip.add_document(EditorDocument.new("res://a.gd", ""))
	strip.add_document(EditorDocument.new("res://b.gd", ""))
	strip.add_document(EditorDocument.new("res://c.gd", ""))
	strip.apply_reorder(0, 2)  # move "a" to the end
	assert_eq(strip.ordered_paths(), ["res://b.gd", "res://c.gd", "res://a.gd"])
	assert_eq(_last_order, ["res://b.gd", "res://c.gd", "res://a.gd"])  # reported via the signal


func test_reorder_noop_for_same_index() -> void:
	var strip: TabStrip = _mount(TabStrip.new())
	strip.set_reorderable(true)
	strip.add_document(EditorDocument.new("res://a.gd", ""))
	strip.add_document(EditorDocument.new("res://b.gd", ""))
	strip.apply_reorder(1, 1)
	assert_eq(strip.ordered_paths(), ["res://a.gd", "res://b.gd"])
