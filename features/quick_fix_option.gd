class_name QuickFixOption
extends RefCounted
## One entry in the Quick Fix (Ctrl+.) menu: a human label and a Callable that performs the edit
## when chosen. Decouples *what fixes are available* (collected by the shell from the pure QuickFix
## layer + the engine) from *how the menu applies them*. Pure data.

var label: String
var apply: Callable

func _init(p_label: String, p_apply: Callable) -> void:
	label = p_label
	apply = p_apply
