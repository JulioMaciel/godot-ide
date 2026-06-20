class_name SyntaxColorStore
## Persists user syntax-colour overrides in Settings section `syntax_colors`, keyed by a target id.
## Colours are stored as hex strings; an empty value means "no override". All static (reads the
## Settings autoload). Target ids: per-name via type_id()/name_id(), or the cat:* category constants.

const PREFIX_TYPE := "type:"     # a specific built-in type, e.g. type:int
const PREFIX_NAME := "name:"     # a specific user class / enum / trait, e.g. name:Creature
const CAT_NUMERIC := &"cat:numeric"       # int + float
const CAT_BUILTIN_TYPE := &"cat:builtin_type" # all built-in types (String, Vector2, Array, …)
const CAT_USER_CLASS := &"cat:user_class" # all project class names
const CAT_ENUM := &"cat:enum"             # all enum names
const CAT_TRAIT := &"cat:trait"           # all trait names
const CAT_STRENUM := &"cat:strenum"       # all string-enum holders
const CAT_KEYWORD := &"cat:keyword"       # all language keywords
const CAT_MEMBER := &"cat:member"         # member/field access + enum values
const CAT_NUMBER := &"cat:number"         # numeric/constant literals
const CAT_FUNCTION := &"cat:function"     # method calls

static func type_id(name: String) -> StringName:
	return StringName(PREFIX_TYPE + name)

static func name_id(name: String) -> StringName:
	return StringName(PREFIX_NAME + name)

static func has(id: StringName) -> bool:
	return not Settings.get_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "").is_empty()

static func color_of(id: StringName) -> Color:
	return Color.html(Settings.get_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "ffffff"))

static func set_color(id: StringName, color: Color) -> void:
	Settings.set_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, color.to_html(false))

static func clear(id: StringName) -> void:
	Settings.set_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "")

## Drops every syntax-colour override (the whole section) — back to all ThemeProvider defaults.
static func clear_all() -> void:
	Settings.erase_section(SettingsKeys.SECTION_SYNTAX_COLORS)
