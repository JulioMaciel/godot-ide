class_name GdScriptLexicon
## Static GDScript vocabulary: keywords plus @GDScript/@GlobalScope globals that
## are not discoverable via ClassDB.

const KEYWORDS: PackedStringArray = [
	"if", "elif", "else", "for", "while", "match", "when", "break", "continue",
	"pass", "return", "class", "class_name", "extends", "is", "in", "as", "self",
	"signal", "func", "static", "const", "enum", "var", "breakpoint", "preload",
	"await", "yield", "assert", "super", "and", "or", "not", "true", "false", "null",
]

const GLOBAL_FUNCTIONS: PackedStringArray = [
	"print", "print_rich", "printerr", "printt", "prints", "push_error",
	"push_warning", "str", "len", "range", "abs", "absf", "absi", "sign", "clamp",
	"clampf", "clampi", "lerp", "lerpf", "inverse_lerp", "remap", "min", "max",
	"minf", "maxf", "mini", "maxi", "pow", "sqrt", "floor", "ceil", "round",
	"snapped", "sin", "cos", "tan", "atan", "atan2", "deg_to_rad", "rad_to_deg",
	"randf", "randi", "randf_range", "randi_range", "randomize", "seed", "typeof",
	"type_string", "is_instance_valid", "is_instance_of", "weakref", "load",
	"instance_from_id", "hash", "wrapi", "wrapf", "move_toward", "ease", "smoothstep",
]

const GLOBAL_CONSTANTS: PackedStringArray = ["PI", "TAU", "INF", "NAN"]

## Built-in (Variant) type names — valid in a type-hint position but NOT in ClassDB.
const BUILTIN_TYPES: PackedStringArray = [
	"int", "float", "bool", "String", "StringName", "NodePath", "Variant",
	"Vector2", "Vector2i", "Vector3", "Vector3i", "Vector4", "Vector4i", "Color",
	"Rect2", "Rect2i", "Transform2D", "Transform3D", "Basis", "Quaternion", "Plane",
	"AABB", "Callable", "Signal", "RID", "Array", "Dictionary", "PackedByteArray",
	"PackedInt32Array", "PackedInt64Array", "PackedFloat32Array", "PackedFloat64Array",
	"PackedStringArray", "PackedVector2Array", "PackedVector3Array", "PackedColorArray",
]
