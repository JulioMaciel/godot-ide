class_name ClassDbIndex
## Wraps ClassDB introspection to list completion members for engine classes.
## Fully available at runtime (no editor needed). Results are cached per class.

# Engine property-/method-dict keys (String, as returned by ClassDB).
const _K_NAME := "name"
const _K_USAGE := "usage"
const _K_TYPE := "type"
const _K_CLASS := "class_name"
const _K_RETURN := "return"

const _SKIP_USAGE := PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP | PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_INTERNAL

static var _all_classes: PackedStringArray = []
static var _member_cache: Dictionary[String, Array] = {}

static func all_classes() -> PackedStringArray:
	if _all_classes.is_empty():
		_all_classes = ClassDB.get_class_list()
		_all_classes.sort()
	return _all_classes

## Methods, properties, signals, constants and enums of a class (incl. inherited).
static func members_of(class_name_str: String) -> Array[CompletionItem]:
	if _member_cache.has(class_name_str):
		return _member_cache[class_name_str]
	var items: Array[CompletionItem] = []
	if ClassDB.class_exists(class_name_str):
		_collect_methods(class_name_str, items)
		_collect_properties(class_name_str, items)
		_collect_signals(class_name_str, items)
		_collect_constants(class_name_str, items)
		_collect_enums(class_name_str, items)
	_member_cache[class_name_str] = items
	return items

static func _collect_methods(class_name_str: String, items: Array[CompletionItem]) -> void:
	for method in ClassDB.class_get_method_list(class_name_str, false):
		var name_str: String = method[_K_NAME]
		if not name_str.begins_with("_"):
			var return_info: Dictionary = method[_K_RETURN]
			var return_type := VariantTypeNames.of(return_info[_K_TYPE], String(return_info[_K_CLASS]))
			items.append(CompletionItem.new(name_str, CompletionItem.Kind.FUNCTION, "", return_type))

static func _collect_properties(class_name_str: String, items: Array[CompletionItem]) -> void:
	for property in ClassDB.class_get_property_list(class_name_str, false):
		var usage: int = property[_K_USAGE]
		if usage & _SKIP_USAGE:
			continue
		var name_str: String = property[_K_NAME]
		if name_str.begins_with("_") or name_str.contains("/"):
			continue
		var property_type := VariantTypeNames.of(property[_K_TYPE], String(property[_K_CLASS]))
		items.append(CompletionItem.new(name_str, CompletionItem.Kind.MEMBER, "", property_type))

static func _collect_signals(class_name_str: String, items: Array[CompletionItem]) -> void:
	for sig in ClassDB.class_get_signal_list(class_name_str, false):
		var name_str: String = sig[_K_NAME]
		items.append(CompletionItem.new(name_str, CompletionItem.Kind.SIGNAL))

static func _collect_constants(class_name_str: String, items: Array[CompletionItem]) -> void:
	for constant in ClassDB.class_get_integer_constant_list(class_name_str, false):
		items.append(CompletionItem.new(constant, CompletionItem.Kind.CONSTANT))

static func _collect_enums(class_name_str: String, items: Array[CompletionItem]) -> void:
	for enum_name in ClassDB.class_get_enum_list(class_name_str, false):
		items.append(CompletionItem.new(enum_name, CompletionItem.Kind.ENUM))
