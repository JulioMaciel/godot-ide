extends "res://tests/framework/test_case.gd"
## Guards IconPickerDialog's curated emoji data (CATEGORIES) — well-formed sections, a generous count,
## and no duplicate emoji across sections (catches copy-paste typos / stray tokens). Pure data, no UI.


func test_categories_are_well_formed() -> void:
	assert_not_empty(IconPickerDialog.CATEGORIES)
	for category in IconPickerDialog.CATEGORIES:
		assert_size(category, 2)               # [section_name, emoji-list]
		assert_true(category[0] is String)
		assert_not_empty(category[0])
		assert_not_empty(category[1])          # a non-empty emoji list


func test_offers_many_unique_emoji() -> void:
	var seen: Dictionary[String, bool] = {}
	for category in IconPickerDialog.CATEGORIES:
		for emoji: String in category[1]:
			assert_not_empty(emoji)
			assert_false(seen.has(emoji), "duplicate emoji: " + emoji)
			seen[emoji] = true
	assert_gt(seen.size(), 100)               # "much more options" — a generous palette
