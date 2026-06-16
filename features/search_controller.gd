class_name SearchController
extends Node
## Coordinates the SearchPanel with the project: runs ProjectSearch (reading live buffers
## via the provider) and re-emits an activated result as `open_requested` for the shell.

signal open_requested(path: String, line: int)

var _panel: SearchPanel
var _root_getter: Callable
var _text_provider: Callable

func setup(panel: SearchPanel, root_getter: Callable, text_provider: Callable) -> void:
	_panel = panel
	_root_getter = root_getter
	_text_provider = text_provider
	_panel.search_submitted.connect(_run)
	_panel.result_activated.connect(func(path: String, line: int, _col: int) -> void: open_requested.emit(path, line))
	_panel.close_requested.connect(_panel.close)

## Ctrl+Shift+F: reveal the panel (focus the query).
func open() -> void:
	_panel.open()

func _run() -> void:
	var root: String = _root_getter.call()
	var matches := ProjectSearch.run(root, _panel.query(), _panel.match_case(), _panel.whole_word(), _text_provider)
	_panel.show_results(matches)
