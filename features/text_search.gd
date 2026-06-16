class_name TextSearch
## Pure, stateless text search/replace over a document string. Returns match positions as
## Vector2i(line, column) (0-based). Used by the find bar / find controller; no UI here.

## All non-overlapping matches of `query`, in document order.
static func find_all(text: String, query: String, match_case: bool, whole_word: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if query.is_empty():
		return result
	var lines := text.split("\n")
	var needle := query if match_case else query.to_lower()
	for line_idx in lines.size():
		var hay: String = lines[line_idx]
		var search_hay := hay if match_case else hay.to_lower()
		var from := 0
		while from <= search_hay.length():
			var pos := search_hay.find(needle, from)
			if pos == -1:
				break
			if not whole_word or _is_whole_word(hay, pos, query.length()):
				result.append(Vector2i(line_idx, pos))
			from = pos + query.length()
	return result

## Replaces every match with `replacement`, returning the new full text.
static func replace_all(text: String, query: String, replacement: String, match_case: bool, whole_word: bool) -> String:
	var matches := find_all(text, query, match_case, whole_word)
	if matches.is_empty():
		return text
	var lines := text.split("\n")
	# Apply right-to-left so earlier match columns stay valid.
	for i in range(matches.size() - 1, -1, -1):
		var m := matches[i]
		var line_text: String = lines[m.x]
		lines[m.x] = line_text.substr(0, m.y) + replacement + line_text.substr(m.y + query.length())
	return "\n".join(lines)

static func _is_whole_word(hay: String, pos: int, length: int) -> bool:
	var before_ok := pos == 0 or not _is_word_char(hay[pos - 1])
	var after := pos + length
	var after_ok := after >= hay.length() or not _is_word_char(hay[after])
	return before_ok and after_ok

static func _is_word_char(ch: String) -> bool:
	return ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")
