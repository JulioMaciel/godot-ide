extends "res://tests/framework/temp_dir_test_case.gd"
## Covers ProjectSearch.run — project-wide text search over .gd files, reading the live buffer
## (via provider) when available, else disk.


func test_finds_matches_across_files() -> void:
	var results := ProjectSearch.run(ROOT, "foo", true, false, Callable())
	assert_size(results, 2)  # a.gd + b.gd; c.gd (.hidden) and notes.txt skipped
	var previews := PackedStringArray()
	for r in results:
		previews.append(r.preview)
	previews.sort()
	assert_eq(previews, ["var foo := 1", "var foo := 2"])


func test_empty_query_returns_empty() -> void:
	assert_empty(ProjectSearch.run(ROOT, "", true, false, Callable()))


func test_empty_root_returns_empty() -> void:
	assert_empty(ProjectSearch.run("", "foo", true, false, Callable()))


func test_text_provider_overrides_disk() -> void:
	# Provider returns non-matching text for a.gd (contributes nothing); b.gd ("" -> disk) matches.
	var provider := func(path: String) -> String:
		return "no match here" if path.ends_with("a.gd") else ""
	var results := ProjectSearch.run(ROOT, "foo", true, false, provider)
	assert_size(results, 1)
	assert_contains(results[0].path, "b.gd")
