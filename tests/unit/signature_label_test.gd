extends "res://tests/framework/test_case.gd"
## Covers SignatureLabel — the BBCode for the signature-help popup (active parameter highlighted).


func _sig(active: int) -> Dictionary:
	return {
		name = "attack",
		params = [{name = "target", type = "Node"}, {name = "power", type = "int"}],
		return_type = "Vector2",
		active = active,
	}


func test_renders_name_params_and_return_type() -> void:
	var label := SignatureLabel.render(_sig(0))
	assert_contains(label, "attack")
	assert_contains(label, "target: Node")
	assert_contains(label, "power: int")
	assert_contains(label, "Vector2")


func test_active_parameter_is_bold() -> void:
	# The first param is active -> bold; check the bold wraps "target", not "power".
	assert_contains(SignatureLabel.render(_sig(0)), "[b][color=#%s]target: Node[/color][/b]" % ThemeProvider.FG.to_html(false))
	# Second param active -> the bold moves to "power".
	assert_contains(SignatureLabel.render(_sig(1)), "[b][color=#%s]power: int[/color][/b]" % ThemeProvider.FG.to_html(false))


func test_param_without_type_shows_only_name() -> void:
	var label := SignatureLabel.render({name = "f", params = [{name = "x", type = ""}], return_type = "", active = 0})
	assert_contains(label, "x")
	assert_true(not label.contains("x:"))  # no dangling colon when the param is untyped


func test_no_return_type_omits_arrow() -> void:
	var label := SignatureLabel.render({name = "f", params = [], active = 0, return_type = ""})
	assert_true(not label.contains("->"))
