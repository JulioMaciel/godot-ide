extends "res://tests/framework/test_case.gd"
## Covers ReturnInserter.with_return — seeding a `return <default>` into a body that has none after a
## func gains a non-void return type. {} means "leave the buffer alone".


func test_replaces_sole_pass_body() -> void:
	var r := ReturnInserter.with_return("func foo() -> int:\n\tpass", 0, "0")
	assert_eq(r["text"], "func foo() -> int:\n\treturn 0")


func test_appends_after_statements() -> void:
	var r := ReturnInserter.with_return("func foo() -> int:\n\tdo_a()\n\tdo_b()", 0, "0")
	assert_eq(r["text"], "func foo() -> int:\n\tdo_a()\n\tdo_b()\n\treturn 0")


func test_preserves_trailing_blank_before_sibling() -> void:
	var src := "func foo() -> int:\n\tdo_a()\n\nfunc bar():\n\tpass"
	var r := ReturnInserter.with_return(src, 0, "0")
	assert_eq(r["text"], "func foo() -> int:\n\tdo_a()\n\treturn 0\n\nfunc bar():\n\tpass")


func test_body_indent_taken_from_body() -> void:
	var r := ReturnInserter.with_return("\tfunc foo() -> int:\n\t\tdo_a()", 0, "0")
	assert_eq(r["text"], "\tfunc foo() -> int:\n\t\tdo_a()\n\t\treturn 0")


func test_skips_when_body_already_returns() -> void:
	assert_empty(ReturnInserter.with_return("func foo() -> int:\n\treturn get_x()", 0, "0"))


func test_skips_on_bare_return() -> void:
	assert_empty(ReturnInserter.with_return("func foo() -> int:\n\treturn", 0, "0"))


func test_return_in_comment_does_not_count() -> void:
	var src := "func foo() -> int:\n\t# return early\n\tdo_a()"
	var r := ReturnInserter.with_return(src, 0, "0")
	assert_eq(r["text"], "func foo() -> int:\n\t# return early\n\tdo_a()\n\treturn 0")


func test_void_default_is_noop() -> void:
	assert_empty(ReturnInserter.with_return("func foo() -> void:\n\tpass", 0, ""))


func test_out_of_range_header_is_noop() -> void:
	assert_empty(ReturnInserter.with_return("func foo() -> int:\n\tpass", 9, "0"))
