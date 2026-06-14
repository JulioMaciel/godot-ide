class_name SettingsKeys
## Centralized StringName keys for settings sections and entries.
## No hardcoded key strings anywhere else — reference these constants.

# Sections
const SECTION_EDITOR := &"editor"
const SECTION_LSP := &"lsp"
const SECTION_UI := &"ui"
const SECTION_DEBUG := &"debug"

# Debug keys
const LOG_ENABLED := &"log_enabled"

# Editor keys
const FONT_SIZE := &"font_size"
const TAB_SIZE := &"tab_size"
const AUTOCOMPLETE_ENABLED := &"autocomplete_enabled"
const LAST_PROJECT_DIR := &"last_project_dir"

# LSP keys
const LSP_HOST := &"host"
const LSP_PORT := &"port"
const LSP_AUTOLAUNCH := &"autolaunch"
