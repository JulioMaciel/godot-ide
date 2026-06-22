extends "res://tests/framework/test_case.gd"
## Covers ClassDbIndex — ClassDB introspection for engine-class completion (available headless,
## results cached).


func _names(items: Array[CompletionItem]) -> PackedStringArray:
	var out := PackedStringArray()
	for item in items:
		out.append(item.text)
	return out


func test_all_classes_includes_known_engine_classes() -> void:
	var classes := ClassDbIndex.all_classes()
	assert_has(classes, "Node")
	assert_has(classes, "Node2D")


func test_members_of_includes_inherited_property() -> void:
	var names := _names(ClassDbIndex.members_of("Node2D"))
	assert_has(names, "position")  # Node2D property
	assert_has(names, "name")      # inherited from Node


func test_unknown_class_has_no_members() -> void:
	assert_empty(ClassDbIndex.members_of("DefinitelyNotAClass"))


func test_virtual_methods_of_lists_engine_hooks_with_args() -> void:
	var virtuals := ClassDbIndex.virtual_methods_of("Node")
	var names := PackedStringArray()
	for v in virtuals:
		names.append(v["name"])
	assert_has(names, "_ready")
	assert_has(names, "_process")
	# `_process(delta: float)` carries its typed argument.
	for v in virtuals:
		if v["name"] == "_process":
			var args: Array = v["args"]
			assert_size(args, 1)
			assert_eq(args[0]["type"], "float")


func test_virtual_methods_excluded_from_members_of() -> void:
	# The two sets never overlap — members_of skips `_`-prefixed names, so override stubs (virtuals)
	# can't collide with ordinary member completions.
	assert_false("_process" in _names(ClassDbIndex.members_of("Node")))


func test_virtual_methods_of_unknown_class_is_empty() -> void:
	assert_empty(ClassDbIndex.virtual_methods_of("DefinitelyNotAClass"))
