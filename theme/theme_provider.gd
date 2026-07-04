class_name ThemeProvider
## Central dark-only palette and Theme builder. Single source of editor colors.
## Palette is JetBrains Rider (Darcula) inspired; the IDE is exclusively dark mode.

const BG := Color("2b2b2b")        # editor background
const SURFACE := Color("3c3f41")   # panels, tree, tabs, status bar
const PANEL := Color("2b2b2b")     # code surface
const OVERLAY := Color("4e5254")
const FG := Color("a9b7c6")        # default text
const FG_DIM := Color("808080")
const ACCENT := Color("ffc66d")

# Syntax palette
const KEYWORD := Color("cc7832")   # orange
const TYPE := Color("56a8f5")      # light blue (class/type names)
const STRING := Color("6a8759")    # green (String literals)
const STRING_NAME := Color("4ec9b0") # teal (StringName &"…" literals — distinct from String green)
const NUMBER := Color("6cb6ff")    # bright blue (numbers)
const CONSTANT := Color("8a9199")  # muted grey (const names — gray-ish, near but not the variable FG)
const COMMENT := Color("808080")   # grey (plain `#` comments)
const DOC_COMMENT := Color("629755") # muted green (`##` documentation comments — Darcula doc-comment hue)
const FUNCTION := Color("ffc66d")  # gold (methods)
const MEMBER := Color("d98fd6")    # vivid magenta (fields / enum members)
const SYMBOL := Color("a9b7c6")

# Editor surfaces
const SELECTION := Color("214283") # Rider selection blue
const CURRENT_LINE := Color("323232")

# Diagnostics
const ERROR := Color("bc3f3c")
const WARNING := Color("bbb529")

const CODE_FONT_PATH := "res://theme/fonts/JetBrainsMono-Regular.ttf"

## Builds a minimal dark Theme; per-control colors are applied as overrides where
## precise control is needed (CodeEdit, status bar). Kept small on purpose.
static func build_theme(font_size: int, ligatures_enabled: bool) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = font_size
	var code_font := FontVariation.new()
	code_font.base_font = load(CODE_FONT_PATH) as Font
	code_font.opentype_features = _ligature_features(ligatures_enabled)
	theme.set_font(&"font", &"CodeEdit", code_font)
	return theme

## calt/liga OpenType tags, explicit both ways so a disabled toggle actually
## overrides HarfBuzz's shape-by-default behavior (not just an absent override).
static func _ligature_features(enabled: bool) -> Dictionary:
	var value := 1 if enabled else 0
	return {"calt": value, "liga": value}
