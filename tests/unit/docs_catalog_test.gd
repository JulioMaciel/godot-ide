extends "res://tests/framework/test_case.gd"
## Covers DocsCatalog — the feature catalog shown in the docs overlay. Guards that every entry is
## well-formed (no empty fields, known section) and that the newly shipped features are documented.


func _titles() -> PackedStringArray:
	var out := PackedStringArray()
	for entry in DocsCatalog.entries():
		out.append(entry.title)
	return out


func test_every_entry_is_well_formed() -> void:
	var sections := [DocsCatalog.AUTOCOMPLETE, DocsCatalog.MATCH, DocsCatalog.QUICK_FIX,
		DocsCatalog.DIAGNOSTICS, DocsCatalog.NAVIGATION, DocsCatalog.TRAITS, DocsCatalog.TYPING,
		DocsCatalog.EDITOR]
	var entries := DocsCatalog.entries()
	assert_not_empty(entries)
	for entry in entries:
		assert_has(sections, entry.section)
		assert_not_empty(entry.title)
		assert_not_empty(entry.description)
		assert_not_empty(entry.example)


func test_new_features_are_documented() -> void:
	assert_has_all(_titles(), ["Override engine methods", "Await a signal", "Postfix templates",
		"Typed return value"])


func test_previously_missing_features_are_documented() -> void:
	# Features that shipped but had no catalog entry until the coverage audit.
	assert_has_all(_titles(), [
		"Enum-keyed Dictionary entry", "String-enum arguments", "Signature help", "Inlay type hints",
		"Ctrl-click go to definition", "Hover type card", "Navigate back / forward",
		"Shadowed engine names", "Return-type picker", "Enum ⇄ string-enum convert",
		"Reopen closed tab", "Toggle comment", "Split editor groups", "File explorer",
		"Doc-comment preview", "Syntax colours"])
