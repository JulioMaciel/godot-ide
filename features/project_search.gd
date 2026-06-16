class_name ProjectSearch
## Pure project-wide text search: walks the project's .gd files, reading live buffer text
## (via the provider) when a file is open, else from disk, and collects matches via the
## shared TextSearch. No UI/state here.

const SCRIPT_EXT := "gd"
const MAX_RESULTS := 1000  # safety cap on huge projects

static func run(root_dir: String, query: String, match_case: bool, whole_word: bool, text_provider: Callable) -> Array[SearchMatch]:
	var results: Array[SearchMatch] = []
	if query.is_empty() or root_dir.is_empty():
		return results
	_scan(root_dir, query, match_case, whole_word, text_provider, results)
	return results

static func _scan(dir_path: String, query: String, match_case: bool, whole_word: bool, provider: Callable, results: Array[SearchMatch]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "" and results.size() < MAX_RESULTS:
		if not entry.begins_with("."):
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_scan(full, query, match_case, whole_word, provider, results)
			elif entry.get_extension() == SCRIPT_EXT:
				_search_file(full, query, match_case, whole_word, provider, results)
		entry = dir.get_next()
	dir.list_dir_end()

static func _search_file(path: String, query: String, match_case: bool, whole_word: bool, provider: Callable, results: Array[SearchMatch]) -> void:
	var text := _text_of(path, provider)
	if text.is_empty():
		return
	var lines := text.split("\n")
	for m in TextSearch.find_all(text, query, match_case, whole_word):
		results.append(SearchMatch.new(path, m.x, m.y, lines[m.x].strip_edges()))
		if results.size() >= MAX_RESULTS:
			return

static func _text_of(path: String, provider: Callable) -> String:
	if provider.is_valid():
		var live: String = provider.call(path)
		if not live.is_empty():
			return live
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text
