extends "res://tests/framework/settings_test_case.gd"
## Covers ReturnTypeLayoutStore — JSON persistence of the picker layout, against an isolated temp
## config (the real settings.cfg is never touched).


func test_default_when_unset() -> void:
	assert_eq(ReturnTypeLayoutStore.current(), ReturnTypeLayout.default_layout())


func test_save_load_round_trip() -> void:
	var layout: Array = ["void", "int", ReturnTypeLayout.make_group("Vectors", ["Vector2"])]
	ReturnTypeLayoutStore.save(layout)
	var back := ReturnTypeLayoutStore.current()
	assert_eq(back[1], "int")
	assert_true(ReturnTypeLayout.is_group(back[2]))
	assert_eq(ReturnTypeLayout.group_name(back[2]), "Vectors")
	assert_eq(ReturnTypeLayout.group_items(back[2]), ["Vector2"] as Array)


func test_reset_restores_default() -> void:
	ReturnTypeLayoutStore.save(["void"])
	ReturnTypeLayoutStore.reset()
	assert_eq(ReturnTypeLayoutStore.current(), ReturnTypeLayout.default_layout())
