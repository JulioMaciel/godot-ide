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
const CAT_NUMBER := &"cat:number"         # numeric literals
const CAT_CONSTANT := &"cat:constant"     # const names (gray-ish)
const CAT_STRING := &"cat:string"         # String literals ("…")
const CAT_STRING_NAME := &"cat:string_name" # StringName literals (&"…")
const CAT_FUNCTION := &"cat:function"     # method calls
const CAT_COMMENT := &"cat:comment"       # plain `#` comments
const CAT_DOC_COMMENT := &"cat:doc_comment" # `##` documentation comments

static func type_id(name: String) -> StringName:
	return StringName(PREFIX_TYPE + name)

static func name_id(name: String) -> StringName:
	return StringName(PREFIX_NAME + name)

# Transient, non-persisted preview override (live colour-picker preview). A single id→colour layer
# sitting on top of Settings: while set, has()/color_of() report it for that id exactly as a real
# override would, so the whole resolution cascade + highlighters preview it without touching disk.
# Cleared on Apply (which writes the real override) or Cancel (rollback — Settings was never touched).
static var _preview_id: StringName = &""
static var _preview_color: Color = Color.WHITE

static func set_preview(id: StringName, color: Color) -> void:
	_preview_id = id
	_preview_color = color

static func clear_preview() -> void:
	_preview_id = &""

static func _is_previewing(id: StringName) -> bool:
	return not _preview_id.is_empty() and id == _preview_id

static func has(id: StringName) -> bool:
	if _is_previewing(id):
		return true
	return not Settings.get_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "").is_empty()

static func color_of(id: StringName) -> Color:
	if _is_previewing(id):
		return _preview_color
	return Color.html(Settings.get_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "ffffff"))

static func set_color(id: StringName, color: Color) -> void:
	Settings.set_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, color.to_html(false))

static func clear(id: StringName) -> void:
	Settings.set_string(SettingsKeys.SECTION_SYNTAX_COLORS, id, "")

## Drops every syntax-colour override (the whole section) — back to all ThemeProvider defaults.
static func clear_all() -> void:
	Settings.erase_section(SettingsKeys.SECTION_SYNTAX_COLORS)
