extends "res://tests/framework/temp_dir_test_case.gd"
## Covers ProjectFiles.gd_files — recursive .gd listing that skips dot-dirs and non-.gd files.


func test_lists_gd_files_recursively_skipping_dot_dirs_and_non_gd() -> void:
	var names := PackedStringArray()
	for f in ProjectFiles.gd_files(ROOT):
		names.append(f.get_file())
	names.sort()
	assert_eq(names, ["a.gd", "b.gd"])  # not c.gd (.hidden) nor notes.txt


func test_empty_root_returns_empty() -> void:
	assert_empty(ProjectFiles.gd_files(""))
