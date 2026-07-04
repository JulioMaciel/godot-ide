class_name SettingsKeys
## Centralized StringName keys for settings sections and entries.
## No hardcoded key strings anywhere else — reference these constants.

# Sections
const SECTION_EDITOR := &"editor"
const SECTION_LSP := &"lsp"
const SECTION_UI := &"ui"
const SECTION_DEBUG := &"debug"
const SECTION_SHORTCUTS := &"shortcuts"  # keyed by ShortcutActions.* -> packed keycode
const SECTION_SYNTAX_COLORS := &"syntax_colors"  # keyed by SyntaxColorStore target id -> hex color
const SECTION_FILE_TREE := &"file_tree"

# Debug keys
const LOG_ENABLED := &"log_enabled"

# Editor keys
const FONT_SIZE := &"font_size"
const CONTEXTUAL_LIGATURES := &"contextual_ligatures"  # calt/liga OpenType features on the code font
const TAB_SIZE := &"tab_size"
const AUTOCOMPLETE_ENABLED := &"autocomplete_enabled"
const LAST_PROJECT_DIR := &"last_project_dir"
const AUTO_TYPE_BY_VALUE := &"auto_type_by_value"
const AUTO_SAVE := &"auto_save"
const HIDE_PRIVATE_MEMBERS := &"hide_private_members"
const OVERRIDE_COMPLETION := &"override_completion" # offer `_ready`/`_process`/… override stubs at class body
const POSTFIX_COMPLETION := &"postfix_completion"   # `expr.if` → `if expr:` postfix templates in completion
const AUTO_SPACE := &"auto_space"
const QUICK_SYMBOLS := &"quick_symbols"
const INPUT_SHIFTING := &"input_shifting"
const NEWLINE_SUGAR := &"newline_sugar"   # empty-line prefix auto-expands to a keyword (v→var …)
const VAR_VALUE_SUGAR := &"var_value_sugar" # `var x 9 ` → `var x := 9` (int/float/bool/StringName/Vector)
const FORCE_RETURN_TYPE := &"force_return_type" # funcs default to `-> void`; right-click the type to change it
const RETURN_TYPE_LAYOUT := &"return_type_layout" # JSON: user order/groups for the return-type picker
const HIGHLIGHT_CURRENT_LINE := &"highlight_current_line"  # tint the line the caret sits on
const LINE_COMMENT_BUTTON := &"line_comment_button"        # floating comment toggle on the focused line
const DOC_COMMENT_PREVIEW := &"doc_comment_preview"        # render `##` doc lines as rich text when unfocused
const INLAY_TYPE_HINTS := &"inlay_type_hints"              # faint `: Type` after an inferred `var x :=` line
const SIGNATURE_HELP := &"signature_help"                  # floating parameter hint while inside a call's `(...)`
const DOUBLE_CTRL_COMMENT := &"double_ctrl_comment"        # double-tap Ctrl toggles the line/block comment
const TRAITS_ENABLED := &"traits_enabled"
const DIAGNOSTICS_ENABLED := &"diagnostics"
const DIAGNOSTICS_EXE := &"diagnostics_exe"  # Godot binary for --check-only ("" -> this app's exe)
const LINT_WARNINGS := &"lint_warnings"      # in-process style-rule warnings (the "yellow")
const SHADOW_ERRORS := &"shadow_errors"      # shadowing Godot base-member/global names -> error
const DUPLICATE_MEMBERS := &"duplicate_members"  # two same-class members sharing a name -> error
const STRENUM_PANEL_OPEN := &"strenum_panel_open"  # whether the strenum tabs panel was left open
const STRENUM_TAB_ORDER := &"strenum_tab_order"    # persisted strenum panel tab order (absolute paths)

# LSP keys
const LSP_HOST := &"host"
const LSP_PORT := &"port"
const LSP_AUTOLAUNCH := &"autolaunch"

# File-tree keys
const HIDDEN_PATHS := &"hidden_paths"      # PackedStringArray of user-hidden absolute paths
const SHOW_HIDDEN_FILES := &"show_hidden_files"  # toggle: ignore the hidden-paths filter
const FOLDER_COLORS := &"folder_colors"    # JSON dict: absolute folder path -> hex colour override
const FILE_ICONS := &"file_icons"          # JSON dict: absolute file path -> emoji icon string
const TAB_LABEL_MODES := &"tab_label_modes"  # JSON dict: absolute file path -> tab label mode (int)
