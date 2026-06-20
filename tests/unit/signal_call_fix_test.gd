extends "res://tests/framework/test_case.gd"
## Covers SignalCallFix.to_direct — rewrites a by-name signal call to the direct Godot 4 form,
## bailing (returns "") on complex receivers or dynamic names.


func test_connect_by_string() -> void:
	assert_eq(SignalCallFix.to_direct("connect(\"pressed\", on_press)"), "pressed.connect(on_press)")


func test_emit_signal_with_receiver_and_arg() -> void:
	assert_eq(SignalCallFix.to_direct("obj.emit_signal(\"done\", x)"), "obj.done.emit(x)")


func test_stringname_first_arg() -> void:
	assert_eq(SignalCallFix.to_direct("connect(&\"pressed\", cb)"), "pressed.connect(cb)")


func test_complex_receiver_bails() -> void:
	assert_eq(SignalCallFix.to_direct("get_node(\"x\").connect(\"p\", cb)"), "")


func test_dynamic_signal_name_bails() -> void:
	assert_eq(SignalCallFix.to_direct("connect(sig_name, cb)"), "")
