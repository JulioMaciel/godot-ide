extends "res://tests/framework/node_test_case.gd"
## e2e for SearchController — runs ProjectSearch over a temp project and feeds the SearchPanel,
## and re-emits an activated result as open_requested for the shell.

const _ROOT := "user://gdide_searchctl_test"

var _opened_path := ""
var _opened_line := -1


func before_test() -> void:
	super.before_test()
	_opened_path = ""
	_opened_line = -1
	_rmtree(_ROOT)
	DirAccess.make_dir_recursive_absolute(_ROOT)
	_write(_ROOT + "/a.gd", "var foo := 1")
	_write(_ROOT + "/b.gd", "var foo := 2")


func after_test() -> void:
	_rmtree(_ROOT)
	super.after_test()


func test_submitting_a_query_populates_the_panel() -> void:
	var root := ProjectSettings.globalize_path(_ROOT)
	var panel: SearchPanel = _mount(SearchPanel.new())
	var controller: SearchController = _mount(SearchController.new())
	controller.setup(panel, func() -> String: return root, Callable())
	panel._query.text = "foo"
	panel.search_submitted.emit()  # -> controller._run -> ProjectSearch -> panel.show_results
	assert_eq(panel._summary.text, "2 in 2 files")


func test_activating_a_result_reemits_open_requested() -> void:
	var panel: SearchPanel = _mount(SearchPanel.new())
	var controller: SearchController = _mount(SearchController.new())
	controller.setup(panel, func() -> String: return "", Callable())
	controller.open_requested.connect(func(path: String, line: int) -> void:
		_opened_path = path
		_opened_line = line)
	panel.result_activated.emit("res://a.gd", 5, 2)
	assert_eq(_opened_path, "res://a.gd")
	assert_eq(_opened_line, 5)  # column dropped (the shell only needs path + line)
