class_name SyntaxColors
## Resolver: a user override (SyntaxColorStore) layered over the ThemeProvider defaults. Static so the
## highlighter factory can ask for a colour without holding state. Resolution order per kind:
## per-name override → category override → ThemeProvider default.

const NUMERIC_TYPES: PackedStringArray = ["int", "float"]

## Colour for a built-in type token (int, String, Array, …): per-type, then numeric category (int/float
## only), then the generic built-in-type category, default.
static func type_color(name: String) -> Color:
	var per_name := SyntaxColorStore.type_id(name)
	if SyntaxColorStore.has(per_name):
		return SyntaxColorStore.color_of(per_name)
	if name in NUMERIC_TYPES and SyntaxColorStore.has(SyntaxColorStore.CAT_NUMERIC):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_NUMERIC)
	if SyntaxColorStore.has(SyntaxColorStore.CAT_BUILTIN_TYPE):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_BUILTIN_TYPE)
	return ThemeProvider.TYPE

## Colour for a user class / strenum holder name: per-name, then the user-class category.
static func user_class_color(name: String) -> Color:
	var per_name := SyntaxColorStore.name_id(name)
	if SyntaxColorStore.has(per_name):
		return SyntaxColorStore.color_of(per_name)
	if SyntaxColorStore.has(SyntaxColorStore.CAT_USER_CLASS):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_USER_CLASS)
	return ThemeProvider.TYPE

## Colour for an enum name: per-name, then the enum category, default.
static func enum_color(name: String) -> Color:
	var per_name := SyntaxColorStore.name_id(name)
	if SyntaxColorStore.has(per_name):
		return SyntaxColorStore.color_of(per_name)
	if SyntaxColorStore.has(SyntaxColorStore.CAT_ENUM):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_ENUM)
	return ThemeProvider.TYPE

## Colour for a trait name: per-name, then the trait category, default.
static func trait_color(name: String) -> Color:
	var per_name := SyntaxColorStore.name_id(name)
	if SyntaxColorStore.has(per_name):
		return SyntaxColorStore.color_of(per_name)
	if SyntaxColorStore.has(SyntaxColorStore.CAT_TRAIT):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_TRAIT)
	return ThemeProvider.TYPE

## Colour for a string-enum holder name: per-name, then the strenum category, default.
static func strenum_color(name: String) -> Color:
	var per_name := SyntaxColorStore.name_id(name)
	if SyntaxColorStore.has(per_name):
		return SyntaxColorStore.color_of(per_name)
	if SyntaxColorStore.has(SyntaxColorStore.CAT_STRENUM):
		return SyntaxColorStore.color_of(SyntaxColorStore.CAT_STRENUM)
	return ThemeProvider.TYPE

## Whether `name` (a class/enum/trait/strenum) has an explicit per-name colour override, as opposed
## to inheriting a category override or the ThemeProvider default. Drives UI cues that should only
## light up for a colour the user picked specifically for this name (e.g. the tab swatch icon).
static func has_user_override(name: String) -> bool:
	return SyntaxColorStore.has(SyntaxColorStore.name_id(name))

# --- Global categories (no per-name targets) --------------------------------

static func keyword_color() -> Color:
	return _category(SyntaxColorStore.CAT_KEYWORD, ThemeProvider.KEYWORD)

static func member_color() -> Color:
	return _category(SyntaxColorStore.CAT_MEMBER, ThemeProvider.MEMBER)

static func number_color() -> Color:
	return _category(SyntaxColorStore.CAT_NUMBER, ThemeProvider.NUMBER)

static func constant_color() -> Color:
	return _category(SyntaxColorStore.CAT_CONSTANT, ThemeProvider.CONSTANT)

static func string_color() -> Color:
	return _category(SyntaxColorStore.CAT_STRING, ThemeProvider.STRING)

static func string_name_color() -> Color:
	return _category(SyntaxColorStore.CAT_STRING_NAME, ThemeProvider.STRING_NAME)

static func function_color() -> Color:
	return _category(SyntaxColorStore.CAT_FUNCTION, ThemeProvider.FUNCTION)

static func comment_color() -> Color:
	return _category(SyntaxColorStore.CAT_COMMENT, ThemeProvider.COMMENT)

static func doc_comment_color() -> Color:
	return _category(SyntaxColorStore.CAT_DOC_COMMENT, ThemeProvider.DOC_COMMENT)

static func _category(id: StringName, fallback: Color) -> Color:
	return SyntaxColorStore.color_of(id) if SyntaxColorStore.has(id) else fallback
