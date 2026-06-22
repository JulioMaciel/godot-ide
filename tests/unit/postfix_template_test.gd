extends "res://tests/framework/test_case.gd"
## Covers PostfixTemplate — the `<receiver>.<id>` → expanded-statement rewrites, caret rules, and the
## trailing-receiver recovery used when committing a postfix completion.


func test_expand_if_wraps_receiver_and_caret_at_end() -> void:
	var r := PostfixTemplate.expand("velocity.length()", "if")
	assert_eq(r["text"], "if velocity.length():")
	assert_eq(r["caret"], r["text"].length())


func test_expand_statement_templates() -> void:
	assert_eq(PostfixTemplate.expand("x", "not")["text"], "not x")
	assert_eq(PostfixTemplate.expand("hp", "return")["text"], "return hp")
	assert_eq(PostfixTemplate.expand("state", "match")["text"], "match state:")
	assert_eq(PostfixTemplate.expand("result", "print")["text"], "print(result)")
	assert_eq(PostfixTemplate.expand("node", "notnull")["text"], "if node != null:")
	assert_eq(PostfixTemplate.expand("ready", "while")["text"], "while ready:")


func test_for_and_var_place_caret_on_placeholder() -> void:
	var f := PostfixTemplate.expand("items", "for")
	assert_eq(f["text"], "for item in items:")
	assert_eq(f["caret"], 4)  # start of the "item" loop-var placeholder

	var v := PostfixTemplate.expand("compute()", "var")
	assert_eq(v["text"], "var name = compute()")
	assert_eq(v["caret"], 4)  # start of the "name" placeholder


func test_expand_unknown_id_is_empty() -> void:
	assert_empty(PostfixTemplate.expand("x", "nope"))


func test_trailing_receiver_recovers_the_chain() -> void:
	assert_eq(PostfixTemplate.trailing_receiver("velocity.length()"), "velocity.length()")
	# Recovers only the trailing expression, ignoring a leading assignment.
	assert_eq(PostfixTemplate.trailing_receiver("x = velocity"), "velocity")
	assert_eq(PostfixTemplate.trailing_receiver("\tget_node(\"a/b\")"), "get_node(\"a/b\")")


func test_ids_lists_every_template() -> void:
	assert_has_all(PostfixTemplate.ids(), ["if", "for", "while", "var", "not", "return", "match", "print", "notnull"])
