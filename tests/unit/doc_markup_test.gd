extends "res://tests/framework/test_case.gd"
## Covers DocMarkup — converting Godot doc markup into RichTextLabel BBCode.


func test_empty_is_empty() -> void:
	assert_eq(DocMarkup.to_rtl(""), "")


func test_plain_text_passthrough() -> void:
	assert_eq(DocMarkup.to_rtl("Just text."), "Just text.")


func test_passthrough_formatting_tags() -> void:
	assert_contains(DocMarkup.to_rtl("[b]bold[/b]"), "[b]bold[/b]")
	assert_contains(DocMarkup.to_rtl("[i]it[/i]"), "[i]it[/i]")


func test_class_reference_is_coloured_name() -> void:
	var out := DocMarkup.to_rtl("See [Sprite2D] node.")
	assert_contains(out, "Sprite2D")
	assert_contains(out, "[color=#")
	assert_false(out.contains("[Sprite2D]"))  # the bare tag is gone


func test_method_and_param_references() -> void:
	assert_contains(DocMarkup.to_rtl("Call [method get_parent]."), "get_parent")
	assert_contains(DocMarkup.to_rtl("the [param value] arg"), "value")


func test_inline_code() -> void:
	var out := DocMarkup.to_rtl("Returns [code]true[/code].")
	assert_contains(out, "[code]")
	assert_contains(out, "true")


func test_codeblocks_keep_gdscript_drop_csharp() -> void:
	var src := "[codeblocks][gdscript]var a = 1[/gdscript][csharp]var b = 2;[/csharp][/codeblocks]"
	var out := DocMarkup.to_rtl(src)
	assert_contains(out, "var a = 1")
	assert_false(out.contains("var b = 2"))


func test_escapes_and_breaks() -> void:
	assert_contains(DocMarkup.to_rtl("an array [lb]0[rb]"), "[0]")
	assert_contains(DocMarkup.to_rtl("line[br]break"), "line\nbreak")
