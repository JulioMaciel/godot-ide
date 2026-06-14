class_name BuiltinTypeMembers
## Curated member -> type maps for common built-in Variant types. These types are
## NOT in ClassDB, so their members can't be introspected at runtime. Carrying the
## member's type lets chains resolve (e.g. `position.x` -> float, `vel.normalized()`
## -> Vector2). Not exhaustive by design.

const _TABLE := {
	"Vector2": {
		"x": "float", "y": "float", "length": "float", "length_squared": "float",
		"normalized": "Vector2", "is_normalized": "bool", "distance_to": "float",
		"distance_squared_to": "float", "dot": "float", "cross": "float",
		"angle": "float", "angle_to": "float", "angle_to_point": "float",
		"direction_to": "Vector2", "rotated": "Vector2", "lerp": "Vector2",
		"slerp": "Vector2", "move_toward": "Vector2", "abs": "Vector2", "sign": "Vector2",
		"floor": "Vector2", "ceil": "Vector2", "round": "Vector2", "clamp": "Vector2",
		"limit_length": "Vector2", "snapped": "Vector2", "project": "Vector2",
		"reflect": "Vector2", "bounce": "Vector2", "orthogonal": "Vector2", "aspect": "float",
	},
	"Vector2i": {
		"x": "int", "y": "int", "length": "float", "length_squared": "int",
		"abs": "Vector2i", "sign": "Vector2i", "clamp": "Vector2i", "snapped": "Vector2i",
		"min": "Vector2i", "max": "Vector2i", "distance_to": "float",
	},
	"Vector3": {
		"x": "float", "y": "float", "z": "float", "length": "float",
		"length_squared": "float", "normalized": "Vector3", "is_normalized": "bool",
		"distance_to": "float", "distance_squared_to": "float", "dot": "float",
		"cross": "Vector3", "angle_to": "float", "direction_to": "Vector3",
		"rotated": "Vector3", "lerp": "Vector3", "slerp": "Vector3",
		"move_toward": "Vector3", "abs": "Vector3", "sign": "Vector3", "floor": "Vector3",
		"ceil": "Vector3", "round": "Vector3", "clamp": "Vector3", "limit_length": "Vector3",
		"snapped": "Vector3", "project": "Vector3", "reflect": "Vector3", "bounce": "Vector3",
	},
	"Vector3i": {
		"x": "int", "y": "int", "z": "int", "length": "float", "length_squared": "int",
		"abs": "Vector3i", "sign": "Vector3i", "clamp": "Vector3i", "snapped": "Vector3i",
		"min": "Vector3i", "max": "Vector3i",
	},
	"Color": {
		"r": "float", "g": "float", "b": "float", "a": "float", "r8": "int", "g8": "int",
		"b8": "int", "a8": "int", "h": "float", "s": "float", "v": "float",
		"lerp": "Color", "darkened": "Color", "lightened": "Color", "blend": "Color",
		"inverted": "Color", "clamp": "Color", "to_html": "String", "luminance": "float",
		"srgb_to_linear": "Color", "linear_to_srgb": "Color", "is_equal_approx": "bool",
	},
	"Rect2": {
		"position": "Vector2", "size": "Vector2", "end": "Vector2", "get_center": "Vector2",
		"get_area": "float", "has_point": "bool", "intersects": "bool", "encloses": "bool",
		"intersection": "Rect2", "merge": "Rect2", "expand": "Rect2", "grow": "Rect2",
		"abs": "Rect2", "has_area": "bool",
	},
	"String": {
		"length": "int", "is_empty": "bool", "begins_with": "bool", "ends_with": "bool",
		"contains": "bool", "find": "int", "rfind": "int", "count": "int", "substr": "String",
		"left": "String", "right": "String", "split": "PackedStringArray", "join": "String",
		"replace": "String", "replacen": "String", "strip_edges": "String", "to_lower": "String",
		"to_upper": "String", "to_int": "int", "to_float": "float", "capitalize": "String",
		"format": "String", "get_extension": "String", "get_basename": "String",
		"get_file": "String", "path_join": "String", "trim_prefix": "String",
		"trim_suffix": "String", "hash": "int", "md5_text": "String", "sha256_text": "String",
	},
	"StringName": {
		"length": "int", "is_empty": "bool", "begins_with": "bool", "ends_with": "bool",
		"contains": "bool", "find": "int", "substr": "String", "to_lower": "String",
		"to_upper": "String", "hash": "int",
	},
	"Array": {
		"size": "int", "is_empty": "bool", "append": "", "append_array": "", "push_back": "",
		"push_front": "", "pop_back": "Variant", "pop_front": "Variant", "pop_at": "Variant",
		"insert": "int", "remove_at": "", "erase": "", "clear": "", "find": "int", "rfind": "int",
		"count": "int", "has": "bool", "sort": "", "sort_custom": "", "reverse": "", "shuffle": "",
		"slice": "Array", "duplicate": "Array", "map": "Array", "filter": "Array", "reduce": "Variant",
		"any": "bool", "all": "bool", "max": "Variant", "min": "Variant", "pick_random": "Variant",
	},
	"Dictionary": {
		"size": "int", "is_empty": "bool", "has": "bool", "has_all": "bool", "get": "Variant",
		"set": "", "keys": "Array", "values": "Array", "clear": "", "erase": "bool", "merge": "",
		"duplicate": "Dictionary", "find_key": "Variant", "get_or_add": "Variant",
	},
}

static func has_type(type_name: String) -> bool:
	return _TABLE.has(type_name)

static func members_of(type_name: String) -> Array[CompletionItem]:
	var items: Array[CompletionItem] = []
	if _TABLE.has(type_name):
		var members: Dictionary = _TABLE[type_name]
		for member_name in members:
			items.append(CompletionItem.new(str(member_name), CompletionItem.Kind.MEMBER, "", str(members[member_name])))
	return items
