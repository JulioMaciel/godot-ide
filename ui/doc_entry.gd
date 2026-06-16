class_name DocEntry
extends RefCounted
## One documented IDE feature: which section it belongs to, a title, a one-line description, and a
## short example/usage snippet. Pure data — the catalog fills it, the overlay renders it.

var section: String
var title: String
var description: String
var example: String

func _init(p_section: String, p_title: String, p_description: String, p_example: String) -> void:
	section = p_section
	title = p_title
	description = p_description
	example = p_example
