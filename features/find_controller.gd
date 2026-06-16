class_name FindController
extends Node
## Coordinates the FindBar with the active CodeEditorView: recomputes matches via the pure
## TextSearch, selects/scrolls to the current match, and applies replacements. Holds the
## match cursor; the bar stays presentation-only and the shell stays thin.

var _bar: FindBar
var _get_view: Callable
var _matches: Array[Vector2i] = []
var _index: int = -1

func setup(bar: FindBar, active_view_getter: Callable) -> void:
	_bar = bar
	_get_view = active_view_getter
	_bar.search_changed.connect(_on_search)
	_bar.find_next.connect(_step.bind(1))
	_bar.find_prev.connect(_step.bind(-1))
	_bar.replace_one.connect(_on_replace_one)
	_bar.replace_all.connect(_on_replace_all)
	_bar.close_requested.connect(_on_close)

## Ctrl+F: open the bar (prefilled with any selection) and select the nearest match.
func open() -> void:
	var view := _view()
	if view == null:
		return
	var prefill := view.get_selected_text() if view.has_selection() else ""
	_bar.open(prefill)  # emits search_changed -> _on_search positions the first match

func _on_search() -> void:
	_recompute()
	var view := _view()
	if view != null and not _matches.is_empty():
		_index = _nearest_index(view)
		_select_current()
	else:
		_bar.set_match_text(0, 0)

func _step(direction: int) -> void:
	if _matches.is_empty():
		return
	_index = wrapi(_index + direction, 0, _matches.size())
	_select_current()

func _on_replace_one() -> void:
	var view := _view()
	if view == null or _index < 0 or _index >= _matches.size():
		return
	var m := _matches[_index]
	var lines := view.text.split("\n")
	var line_text: String = lines[m.x]
	lines[m.x] = line_text.substr(0, m.y) + _bar.replacement() + line_text.substr(m.y + _bar.query().length())
	view.set_document_text("\n".join(lines), m.x, m.y + _bar.replacement().length())
	_recompute()
	if _index >= _matches.size():
		_index = 0
	_select_current()

func _on_replace_all() -> void:
	var view := _view()
	if view == null:
		return
	var replaced := TextSearch.replace_all(view.text, _bar.query(), _bar.replacement(), _bar.match_case(), _bar.whole_word())
	view.set_document_text(replaced, view.get_caret_line(), view.get_caret_column())
	_index = -1
	_recompute()

func _on_close() -> void:
	_bar.close()
	var view := _view()
	if view != null:
		view.grab_focus()

# --- Helpers ----------------------------------------------------------------

func _recompute() -> void:
	var view := _view()
	if view == null:
		_matches = []
	else:
		_matches = TextSearch.find_all(view.text, _bar.query(), _bar.match_case(), _bar.whole_word())
	_bar.set_match_text(_index + 1 if _index >= 0 else 0, _matches.size())

func _select_current() -> void:
	var view := _view()
	if view == null or _index < 0 or _index >= _matches.size():
		return
	var m := _matches[_index]
	var length := _bar.query().length()
	view.select(m.x, m.y, m.x, m.y + length)
	view.set_caret_line(m.x)
	view.set_caret_column(m.y + length)
	view.center_viewport_to_caret()
	_bar.set_match_text(_index + 1, _matches.size())

func _nearest_index(view: CodeEditorView) -> int:
	var caret_line := view.get_caret_line()
	var caret_col := view.get_caret_column()
	for i in _matches.size():
		var m := _matches[i]
		if m.x > caret_line or (m.x == caret_line and m.y >= caret_col):
			return i
	return 0

func _view() -> CodeEditorView:
	var v: Variant = _get_view.call()
	return v if v is CodeEditorView else null
