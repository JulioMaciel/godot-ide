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
