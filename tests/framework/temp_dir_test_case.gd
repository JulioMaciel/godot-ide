extends "res://tests/framework/test_case.gd"
## Base for suites that need a throwaway directory tree of .gd files on disk. Creates a fixed
## tree under user:// before each test and recursively removes it after. Tree:
##   <ROOT>/a.gd          ("var foo := 1" + a func)
##   <ROOT>/sub/b.gd      ("var foo := 2")
##   <ROOT>/.hidden/c.gd  (must be skipped by scanners — dot-dir)
##   <ROOT>/notes.txt     (must be skipped — not .gd)

const ROOT := "user://gdide_scan_test"


func before_test() -> void:
	_rmtree(ROOT)  # clean any leftovers from a crashed run
	DirAccess.make_dir_recursive_absolute(ROOT + "/sub")
	DirAccess.make_dir_recursive_absolute(ROOT + "/.hidden")
	_write(ROOT + "/a.gd", "var foo := 1\nfunc bar():\n\tpass")
	_write(ROOT + "/sub/b.gd", "var foo := 2")
	_write(ROOT + "/.hidden/c.gd", "var foo := 3")
	_write(ROOT + "/notes.txt", "foo in a text file")


func after_test() -> void:
	_rmtree(ROOT)
# _write / _rmtree are inherited from test_case.gd.
