# This Godot Project

Intends to be a minimalist multi-tab Godot script focused editor. Having default Godot editor script as base, but enhancing with some fancy IDE features from VSCODE and Jetbrains Rider. Like multi-tabs, better autocomplete, recommendations based on context, and auto highlighted compile errors in line.

Whenever it makes sense, the IDE should be able to customize several features on a settings panel.

Native and exclusively Dark mode focused.

---

# Git workflow

- **Never create branches in this project.** Work directly on `master`.
- **Never commit.** Do not run `git commit` (or push) — the user always commits
  changes manually. Leave edits in the working tree for them to review and commit.

---

# Project rules — read and apply before any GDScript / Godot work

## GDScript Typing
Every variable must end up with a concrete, non-`Variant` type. `:=` (inference)
is fine when the right-hand side has a known type; never use `:=` on a
`Variant`-returning expression — it silently infers `Variant`. Use explicit
`var x: T = expr` there instead.

- OK: `var count := 0`, `var size := get_size()` (returns `int`), `var x: int = 0`
- ERROR: `var data := cfg.get("k")` (returns `Variant`) → `var data: int = cfg.get("k")`

Type Arrays and Dictionaries with concrete element types; prefer PackedArrays for
Godot native types (SIMD support):

```gdscript
var my_array: Array[int]
var positions: PackedVector2Array       # PackedArray for native types (SIMD)
var my_dict: Dictionary[int, StringName]

# Inner typed collections are NOT yet supported:
# var x: Dictionary[int, Array[int]]    ← invalid
```

## No Hardcoded Strings
Never use hardcoded string literals for dictionary keys, input actions, signal
names, theme overrides, or similar keys — use constant `StringName` values.

- RULE: Always pre-declare as `const K_NAME := &"name"` at file scope
- PATTERN: `data["name"]` → ERROR
- PATTERN: `const K_NAME := &"name"` + `data[K_NAME]` → OK

```gdscript
# ❌ WRONG — typo-prone, hard to refactor
Input.is_action_just_pressed("move_left")

# ✅ CORRECT — centralized StringName constant
Input.is_action_just_pressed(InputActions.MOVE_LEFT)
```

---

## SRP decoupling rule
Follow the Single Responsibility Principle (SRP) to keep everything as decoupled
as possible on all layers. No monolith classes or files. Follow data-oriented
design when it makes sense.

**Why:** The user considers this a fundamental, non-negotiable project rule.
Monolithic classes violate this by accumulating responsibilities and creating
tight coupling.

**How to apply:** Every class should have one focused responsibility. Prefer
composition (small objects held by a coordinator) over monolithic god-objects.
Classes should work decoupled from each other — communicate through data/signals,
not direct method calls where possible. Follow data-oriented patterns (separate
data from logic, process arrays of data) when it makes sense. Applies to
GDScript, Rust, and any other layer. Never append new concerns to an existing
class — create a new focused class instead.

---

# Validate after every change (headless parse check)

Run headless to catch syntax/parse errors after changes:

```powershell
C:\Users\User\Documents\Godot\exe\Godot_v4.6.1-stable_win64.exe --headless --editor --quit
```

---

# Pre-build UI in scene files, not runtime from scripts

For easier UI visualization and customization, whenever it makes sense, build UI scenes and refer node using Godot unique access (throug % mark), not using scene tree node paths. 

---

# Ongoing notes & decisions

- **RULE: Never create external memory files.** Do not write to any out-of-repo
  memory store (e.g. `~/.claude/.../memory/`, `MEMORY.md`). All durable project
  knowledge — decisions, conventions, context worth remembering — goes in this
  CLAUDE.md, in-repo and version-controlled.

Append focused, dated entries below as decisions are made.

## 2026-06-14 — MVP scaffold (editing shell + LSP autocomplete)

Architecture confirmed: **standalone** Godot 4.6 app; code intelligence from
Godot's built-in **GDScript LSP** (WebSocket, default `127.0.0.1:6005`); **pure
GDScript** first (Rust gdext deferred). Plan:
`~/.claude/plans/lets-design-this-godot-keen-mountain.md`.

Implemented, SRP-decoupled (downward calls, upward signals; controllers never
call each other):
- `core/` — `Settings` autoload (ConfigFile) + `SettingsKeys` + `ShortcutActions`.
- `theme/` — `ThemeProvider` (dark palette) + `GdScriptHighlighterFactory`.
- `documents/` — `EditorDocument` (data) + `DocumentStore` (open-set source of truth).
- `ui/` — `CodeEditorView` (CodeEdit per doc), `TabStrip`, `ProjectFileTree`, `StatusBar`.
- `lsp/` — `LspTransport` (WebSocketPeer + Content-Length framing), `LspClient`
  (JSON-RPC: initialize/didOpen/didChange/didClose/completion/diagnostics),
  `LspServerLauncher` (optional, unused for now), `LspKeys`, `LspUri`,
  `map/` `LspPositionMapper` (UTF-16) + `LspCompletionMapper`.
- `features/` — `CompletionController` (MVP highlight) + `SyncController`.
- `main/` — `editor_shell.gd/.tscn` thin coordinator; set as `run/main_scene`.

Validated: headless parse + app boot both clean (exit 0, no errors). NOT yet
exercised end-to-end: the live LSP completion round-trip (needs a running Godot
editor hosting the language server for the opened project).

**Runtime-verify items (carried from plan):**
- Whether `--headless --editor` keeps the LSP enabled (else launch a normal editor
  for the endpoint via `LspServerLauncher`).
- LSP WebSocket framing: assumed `Content-Length:` header per text frame —
  confirm against a real Godot LSP.
- Async completion: options are applied after the round-trip via
  `update_code_completion_options(true)`; confirm the popup still shows.
- `JSONRPC` is a native Godot class — never name a const/member `JSONRPC`
  (we use `LspKeys.JSON_RPC`).

**Not yet built (next phases):** inline diagnostics (`DiagnosticsController`),
settings panel UI, hover/signature/go-to-def, command palette, Rust gdext.

### Follow-up fixes (2026-06-14)
- **Startup opens a default project**: `EditorShell.DEFAULT_PROJECT_DIR =
  C:/Users/User/Documents/Godot/stronghold`, loaded in `_restore_last_project()`.
- **GOTCHA — blank editor**: a code-built child Control needs
  `set_anchors_and_offsets_preset(PRESET_FULL_RECT)`, NOT `set_anchors_preset(...)`.
  Anchors-only leaves offsets at 0 → the `CodeEdit` stayed `0x0` and drew nothing
  when a file was opened while the app was idle (no later layout pass to resize it).
  Reproduced reliably only with realistic timing (open after ~1.5s idle), not when
  files were opened at startup frame 0. Verify rendering by snapshotting a real
  frame: `get_viewport().get_texture().get_image().save_png(...)`.

### ARCHITECTURE PIVOT (2026-06-14) — dropped LSP, built our own in-process engine
**Why:** requiring a separate running Godot editor to host the LSP defeats the
purpose of a *standalone* app. The engine's GDScript completion
(`GDScriptLanguage::complete_code`) is editor/tools C++ and is **not exposed** to
GDScript or GDExtension, so it cannot be embedded. So we build our own using
runtime introspection — which our app has because it IS a Godot app.

Confirmed by probe (kept for reference): Godot 4's LSP is **raw TCP + Content-Length
framing** (NOT WebSocket — that was Godot 3), and `--editor --headless` DOES host it
on `127.0.0.1:6005`. We chose not to depend on it.

**`lsp/` and `features/sync_controller.gd` were deleted.** New `intel/` package
(all runtime, no editor, synchronous):
- `class_db_index` — engine class members via `ClassDB` (works at runtime; cached).
- `builtin_type_members` — curated members for built-in Variant types (Vector2,
  String, Array, …) which are NOT in ClassDB.
- `project_class_index` — scans project for `class_name` + `extends`.
- `document_scanner` — regex scan of one document (symbols, extends, local var types).
- `type_resolver` — receiver-before-`.` → type (`self`, ClassName, typed local var).
- `completion_engine` — global vs member completion orchestration.
- `completion_item` / `completion_item_mapper` — data + CodeEdit option mapping.
`CompletionController` is now synchronous (engine call → CodeEdit options).
StatusBar shows `Autocomplete: on/off` (was LSP status).

**Verified end-to-end** (headless snapshot of the real popup): `self.` lists the
script's members; `var x: Sprite2D` → `x.` lists 508 ClassDB members incl.
`texture`/`position`; global context ~1633 items. ClassDB introspection confirmed
available in a non-editor runtime.

**User types are first-class (2026-06-14):** members resolve recursively up the
`extends` chain (user -> user -> ... -> engine class; cycle-guarded, terminates at
ClassDB which already lists inherited native members). `class_name` with no
`extends` defaults to `RefCounted`. The engine reads source from **live open
buffers** via a text provider (`EditorShell._provide_document_text` -> DocumentStore),
so unsaved edits in any tab complete immediately; the project index is refreshed on
document open and save (`ProjectClassIndex.update_file`). Verified: `var c: Creature`
-> `c.` shows own `current_life` + inherited `get_class`; `_Thing.` shows its consts;
an unsaved `injected_member` is visible across tabs.

### Type-aware chain resolution (2026-06-14) — the "Rider feeling"
Every member now carries a resolved `type_name`, so member access resolves the
receiver as a CHAIN hop-by-hop and lists the final type's members:
- `CompletionItem.type_name`; `intel/variant_type_names.gd` maps Variant.Type
  (+object class hint) → type name.
- `ClassDbIndex` fills property types and method **return** types.
- `DocumentScanner` captures `var x: T`, `const x: T`, `func f() -> T`.
- `BuiltinTypeMembers` is now member→type (e.g. `Vector2.normalized` → `Vector2`).
- `CompletionEngine`: `_re_chain` extracts the receiver expression, `_split_chain`
  splits hops honouring parens, `_resolve_head_type` resolves the head (self / class
  / typed-or-inferred local / inherited property), then each hop walks
  `_type_of_member`.
Verified headless: `position.` (inherited Node2D prop) → Vector2 members;
`velocity.normalized().` → Vector2; `get_parent().` → Node (return type);
`c.combat_creature_target.` → Creature (user chain); real-file `current_position.`
→ Vector2 popup captured.

### Rider-feel batch (2026-06-14)
- **As-you-type trigger**: `CodeEditorView._maybe_autocomplete` requests completion
  on every identifier char, `.`, or `=` (CodeEdit only auto-triggers on prefix chars,
  so typing letters showed nothing before).
- **Enum / 3rd-level**: `GE.DIRECTION.SOUTH` resolves — user-class enum members carry
  a qualified `Class.Enum` type; `_collect_members` returns enum values for any
  `"X.Y"` type. `DocumentScanner.enum_values` strips `#` comments first.
- **Type-inferred `=`**: `var x: GE.DIRECTION =` (caret after `=`) offers the declared
  type's members (`_re_assign` + `_resolve_type_expression`). Current-doc enums are
  qualified via the doc's `class_name`.
- **Ranking**: `CompletionItem.location` (LOC_LOCAL 0 / LOC_USER 512 / LOC_NATIVE 1024)
  → CodeEdit completion location; current-doc symbols rank above project user code
  above engine/native API. Case-insensitive matching is CodeEdit's built-in behaviour.
- **Theme**: `ThemeProvider` palette is now JetBrains Rider (Darcula) inspired
  (#2b2b2b bg, orange keywords, blue types, gold methods, purple members).
- **Debug log**: gated by `debug/log_enabled` setting (default true); `DebugLog.set_enabled`.
  Keep + expand logging as features land; flip default to false later.

### Completion popup behaviour (2026-06-14) — CodeEdit quirks
Probed CodeEdit headlessly (create CodeEdit, set text/caret, add options,
`update_code_completion_options(true)`, read `get_code_completion_options()` /
`get_code_completion_selected_index()`):
- CodeEdit completion matching IS case-insensitive (`sou` matches `SOUTH`).
- **An empty-word popup only shows if the char before the caret is in
  `code_completion_prefixes`.** So `=` / `(` / `:` are now prefixes (enables the
  `var x: T =` popup and call/type-hint popups). For Ctrl+Space anywhere,
  `CodeEditorView._force_completion` TEMPORARILY adds the preceding char to the
  prefixes, requests (synchronous), then restores them.
- `request_code_completion(true)` is synchronous (options available immediately).
- Script `_gui_input` runs before CodeEdit's native handler, so accepting the event
  there is authoritative: Ctrl+Space → `_force_completion`; typing `.` while a
  suggestion is highlighted → `confirm_code_completion()` + insert `.` (Rider-style
  accept-and-continue). Verified Ctrl+Space dispatch via `Viewport.push_input`.
- As-you-type: `_maybe_autocomplete` requests on each identifier char / `.` / `=`.

### Batch (2026-06-14) — assignment hierarchy, type-hints, session, autofix, colors
- **`=` hierarchy**: after `=` the completion offers the declared type FIRST
  (`GE.DIRECTION`), then enum values inserted fully-qualified
  (`GE.DIRECTION.NORTH` via `CompletionItem.insert_text`) — bare `= NORTH` is invalid.
- **`:` type-only**: in a type-hint position (`var x:`, param `: `, `-> `) only types
  are offered (project classes + `GdScriptLexicon.BUILTIN_TYPES` + ClassDB), no
  locals/keywords. Detected by `_re_type_decl/_param/_return`.
- **Session persistence**: `core/session_store.gd` (ConfigFile `user://session.cfg`)
  saves open files / active / per-file caret; `EditorShell._restore_session` reopens
  them on launch. Saved on tab open/close/active-change, a 4s autosave Timer, and
  `NOTIFICATION_WM_CLOSE_REQUEST` (with `set_auto_accept_quit(false)`). `_restoring`
  guard avoids save-churn during restore.
- **Typing auto-fix**: `CodeEditorView._apply_typing_fixes` collapses a just-typed
  mid-line double space (skips leading indentation and string/comment context via
  `_in_string_or_comment`). Conservative; more fixes can be added here.
- **Colors**: `member_variable_color` DOES work (colors `.member`); the old
  `#9876aa` just read gray. Members/enum-member access now `#d98fd6` (vivid magenta),
  numbers/constants `#6cb6ff`. CodeHighlighter can't semantically detect enum
  *declaration* names (no `.`), so those stay default fg — a known limit.

### Batch (2026-06-14) — semantic colors, enum `=` auto-insert, func parens
- **Semantic highlighting**: `GdScriptHighlighterFactory.create(doc_text, project_classes)`
  also colors document enum names + project class names (TYPE/blue), enum VALUES
  (MEMBER/magenta) and consts (NUMBER) by adding them as keyword colors — fixes the
  "enum declaration names/values are gray" gap CodeHighlighter can't do itself. Built at
  `_create_view`, rebuilt in `_save_active` so new symbols color on save.
- **Enum `=` auto-insert**: on `=` in `var x: <EnumType> =` the controller does NOT show
  a type-choice popup; `CompletionEngine.enum_assignment_type` detects the enum and
  `CompletionController._insert_enum_path` inserts ` GE.DIRECTION.` then re-requests → the
  value popup. The old assignment-popup branch was removed from `complete()`; non-enum `=`
  falls through to global completion.
- **Function declaration UX** (`CodeEditorView`): completion is suppressed while typing a
  func name (`^\s*func\s+\w*$`) or a param name (`...([^):]*$`). A space right after
  `func name` becomes `name()` with the caret between the parens (`_complete_func_parens`).

**Known limits (next):** method-arg / `:=` inference only covers `Type(...)` and
`Type.new()` forms; built-in member tables are a curated subset; typed-collection
element types (`Array[Debuff]` → element) not unwrapped; inner classes and native-class
enum values not handled.
GOTCHA: after adding a new `class_name` script, run `--editor --quit` once to
refresh `.godot/global_script_class_cache.cfg`, else game runs fail to find it.