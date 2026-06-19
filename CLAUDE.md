# This Godot Project

Intends to be a minimalist multi-tab Godot script focused editor. Having default Godot editor script as base, but enhancing with some fancy IDE features from VSCODE and Jetbrains Rider. Like multi-tabs, better autocomplete, recommendations based on context, and auto highlighted compile errors in line.

Whenever it makes sense, the IDE should be able to customize several features on a settings panel.

Native and exclusively Dark mode focused.

---

# Knowledge base layout (read this first)

Project knowledge is split across three in-repo, version-controlled files:

- **`CLAUDE.md`** (this file) — always-loaded durable context: project rules,
  architecture map, gotchas, the diagnostics mechanism, and standing decisions.
  Keep it lean.
- **`DEVLOG.md`** — the detailed, dated implementation history (how each feature
  was built: class/method/regex names, verification notes). **Read it on demand**
  when you need the blow-by-blow on a specific feature; do not load it for every
  task.
- **`TODO.md`** — forward-looking candidate features (not started until explicitly
  discussed and planned).

**RULE: Never create external memory files** (e.g. `~/.claude/.../memory/`,
`MEMORY.md`). All durable project knowledge stays in-repo — in this file or
`DEVLOG.md`. When a decision is made, add a dated entry to `DEVLOG.md`; if it
changes a standing rule/decision, also update the relevant section here.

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

Signals are stricter: reference them **directly** (`pressed.connect(cb)`,
`pressed.emit()`) — never by name, not even as a `StringName`.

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

## Pre-build UI in scene files, not runtime from scripts
For easier UI visualization and customization, whenever it makes sense, build UI
scenes and refer to nodes using Godot unique access (the `%` mark), not scene-tree
node paths.

---

# Validate after every change (headless parse check)

Run headless to catch syntax/parse errors after changes:

```powershell
C:\Users\User\Documents\Godot\exe\Godot_v4.6.1-stable_win64.exe --headless --editor --quit
```

**GOTCHA: `--editor --quit` can exit 0 _with_ script parse errors — check
**stderr**, not just the exit code.** (See more headless gotchas below.)

---

# Architecture map (current)

Standalone Godot 4.6 app; **pure GDScript**; code intelligence is our **own
in-process introspection engine** (no LSP — see standing decisions). SRP-decoupled:
downward calls, upward signals; controllers never call each other — `main/editor_shell.gd`
is the only coordinator.

- `core/` — `Settings` autoload (ConfigFile) + key constants; shortcut system
  (`ShortcutActions`/`ShortcutDefaults`/`ShortcutRegistry`); `SessionStore`;
  `SyntaxColorStore`; `DebugLog`.
- `theme/` — `ThemeProvider` (Rider/Darcula-inspired dark palette),
  `GdScriptHighlighterFactory`, `SyntaxColors` resolver, `diagnostic_icons`.
- `documents/` — `EditorDocument` (data), `DocumentStore` (open-set source of
  truth), `DocumentSaver` (file write).
- `intel/` — the completion/intel engine (all runtime introspection, synchronous,
  no editor): `ClassDbIndex`, `BuiltinTypeMembers`, `ProjectClassIndex`,
  `DocumentScanner`, `TypeResolver`, `CompletionEngine` (orchestrator),
  `CompletionItem` (+ mapper), `variant_type_names`, and trait parsing
  (`trait_block` / `trait_block_parser` / `trait_index`).
- `features/` — controllers (Nodes) + pure helpers: completion, auto-save,
  auto-type, auto-format/spacing, find/search, diagnostics (`gdscript_checker`,
  `diagnostic_parser`, `gd_linter`, `diagnostics_controller`, `quick_fix` /
  `signal_call_fix`, `trait_collision`, `project_diagnostics_runner`), traits
  (`trait_mirror` / `trait_sync` / `trait_controller`), sugar (`match_fill`,
  `new_line_sugar`, `enum_strenum_convert`, string-enum), `editor_group_tree`.
- `ui/` — `CodeEditorView` (a `CodeEdit` per doc), `EditorGroup` (split-panel
  leaf), `TabStrip`, `ProjectFileTree`, `StatusBar`; panels (`settings_panel`,
  `find_bar`, `search_panel`, `problems_panel`, `docs_overlay`); dialogs
  (`PopupWindow` base + rename / file-name / color-picker); context menus
  (tab / file / editor / quick-fix).
- `main/` — `editor_shell.gd` / `.tscn`: the thin coordinator (`run/main_scene`).

**Code intelligence behaviour:** members resolve up the `extends` chain
(user → user → … → ClassDB; `class_name` with no `extends` defaults to
`RefCounted`). Source comes from **live open buffers** via a text provider, so
unsaved edits complete immediately. Member access resolves the receiver as a
**chain**, hop-by-hop, to the final type's members.

**Startup:** opens `EditorShell.DEFAULT_PROJECT_DIR` and restores the previous
session (open files, active tab, per-file caret, and split layout).

**Default shortcuts** (all rebindable in settings): `Ctrl+S` save · `Ctrl+O` open
· `Ctrl+,` settings · `Ctrl+F` find/replace · `Ctrl+Shift+F` project search ·
`F12` go-to-def · `F2` rename · `Ctrl+.` quick-fix / context action ·
`Ctrl+Shift+M` problems panel · `Ctrl+Shift+B` project scan · `Alt+Home` docs
overlay (`Esc` closes).

---

# Standing decisions (the "why" — don't re-litigate)

- **No LSP; our own in-process intel engine.** Requiring a separate running editor
  defeats a *standalone* app, and `GDScriptLanguage::complete_code` is editor-only
  C++, not exposed to GDScript/GDExtension. We use runtime `ClassDB` introspection
  instead (confirmed available in a non-editor runtime). _Reference:_ Godot 4's LSP
  is **raw TCP + Content-Length framing** (not WebSocket; that was Godot 3), hosted
  by `--editor --headless` on `127.0.0.1:6005` — we chose not to depend on it.
- **`struct` = plain GDScript classes** (no struct keyword, no Dictionary masking).
  A Dictionary backend gives no value-semantics advantage (both are reference
  types) and adds a huge `p.x` ↔ `p[&"x"]` masking burden. A `class_name` with
  typed `var` fields gives `p.x` + autocomplete + type-safety natively. Masking is
  dropped / off the critical path.
- **Traits = synced `#region` mixins** (NOT interfaces — they share concrete code,
  no conformance contract). A trait is defined in its own `.gd` as
  `#region @trait Name … #endregion`; implementers carry a **read-only mirror**
  headed `#region @trait Name (from res://path.gd)`. Saving the definition file
  re-syncs every mirror project-wide. Pure GDScript (regions are comments); all
  magic is IDE-side. Gated by `editor/traits_enabled`.
- **String-enums** = a global `class_name` holding `StringName` consts
  (`Direction.south`); value = `to_snake_case(Enum) + "_" + to_snake_case(member)`
  (prefixed to avoid key collisions). Recognized as enums for completion. The
  `strenum Name: a, b` form is one-way sugar that expands to the holder class.
- **Rust (gdext) deferred.** GDScript-only unless a feature makes a Rust layer a
  strong necessity; keep notes on how a Rust layer *would* work meanwhile.
- **Typing transforms rejected as unsafe** (don't rebuild without a new trigger
  key): `=`→`+` and `8`→`*` (collide with assignment / the digit 8), and `1`→`!`
  (a bare `1` is valid wherever unary `!` fits). Only the safe input-shifting subset
  ships (`7`→`&&`, `\`→`||`, default off).

---

# Gotchas & hard-won lessons

**Validation / headless**
- `--editor --quit` can exit 0 *with* parse errors — check **stderr**, not just the
  exit code.
- After adding a new `class_name`, run `--editor --quit` once to refresh
  `.godot/global_script_class_cache.cfg`, else game runs fail to find it.
- `--script` runs do NOT register autoload globals (`Settings`) — any class
  referencing an autoload fails to compile there. Verify autoload-dependent code via
  a normal scene run (`exe --path <proj> res://scene.tscn`), not `--script`.
- A headless run that "hangs" is usually a scene whose root **script failed to
  load** → `_ready` never runs → nothing calls `quit()`. Suspect a parse error
  (check stderr) before suspecting deadlock.
- Verify rendering by snapshotting a real frame:
  `get_viewport().get_texture().get_image().save_png(...)`.

**GDScript / typing**
- `editor_shell.gd` has **no `class_name`**, so a var typed `Control` makes every
  `shell._x` access a `Variant` → `var d := shell._x.foo()` is a parse error
  (`:=` on Variant). Use explicit `var d: T = …`.
- GDScript **lambdas capture locals by value** — `signal.connect(func(): got = true)`
  never updates an outer local; use a **member** var (captured via `self`) for
  signal flags in tests.
- A helper returning untyped `Array` makes `arr[i]` a Variant → `:=` on an
  expression using it fails to infer. Return a typed `PackedStringArray` / `Array[T]`.
- Pass `Array[String]` (not `PackedStringArray`) when a helper appends to a list
  **by reference** — packed arrays are copy-on-write and appends may not propagate.
- `JSONRPC` is a native Godot class — never name a const/member `JSONRPC`.

**CodeEdit / UI**
- A code-built child Control needs `set_anchors_and_offsets_preset(PRESET_FULL_RECT)`,
  NOT `set_anchors_preset(...)` — anchors-only leaves offsets 0 → a 0×0 control that
  draws nothing if no later layout pass resizes it. (Relatedly: anchor the dock
  **holder**, not the active group, or a collapsed split leaves it 0-height.)
- CodeEdit's empty-word completion popup only shows if the char before the caret is
  in `code_completion_prefixes` (so `=`/`(`/`:` are added as prefixes; Ctrl+Space
  temporarily adds the preceding char). `request_code_completion(true)` is
  synchronous. Script `_gui_input` runs **before** CodeEdit's native handler.
- CodeEdit emits `text_changed` **deferred** (end of frame) — a synchronous test
  reads stale text; await a frame after a keypress.
- RMB is handled in `CodeEditorView._gui_input`; `context_menu_enabled = false`
  disables CodeEdit's built-in menu in favour of ours.
- A plain `Window` has **no built-in Escape-to-close** — extend
  `ui/popup_window.gd` (`PopupWindow`).

**Drag & drop**
- Godot's drop search climbs the parent chain but **stops at the first control with
  `mouse_filter == STOP`** (`CodeEdit` / `TabBar` / plain `Control` default to STOP;
  only `Container`s default to PASS). So a `Container` drop target sitting under a
  STOP child never receives the drop — the STOP child must implement
  `_can_drop_data` / `_drop_data` itself (or forward the drop up via signal).
- Drag/drop e2e (headless): `InputEventMouseMotion.relative` MUST be set per motion
  (drag detection accumulates it); set `get_window().size` (headless defaults to
  64×64); the drop **position** is unreliable (DummyDisplayServer pins the mouse to
  `(0,0)`) so verify edge/target via a direct `accept_drop(global_pos, …)` call, not
  the simulated landing point; moving a doc out can empty + free its source group
  (don't hold a stale group reference across a move).

---

# Diagnostics mechanism (reference)

- **No GDScript API for structured parse errors.** `GDScript.reload()` returns
  OK / ERR_PARSE_ERROR (43) only (no line/message). Real diagnostics with line +
  message come from the CLI:
  `<godot> --headless --path <proj> --check-only --script res://file.gd`, which
  prints `SCRIPT ERROR:` + `at: … (res://file.gd:line)` to **stderr**. We spawn it
  via `OS.execute(read_stderr=true)` (~0.2–1s) on a background thread.
- **Compiler warnings are NOT reachable headless** — `--check-only` emits no
  `WARNING:` lines even with warnings enabled in project.godot (it's an editor/LSP
  path). So "yellow" diagnostics are our **own in-process lints** (`features/gd_linter.gd`)
  enforcing this file's rules; quick-fixes live in `features/quick_fix.gd`. Extend
  by adding a rule + regex to `GdLinter` (and a parallel fixer).
- **Project-wide scan via `--editor --quit` is unreliable** (doesn't report parse
  errors for loose `.gd` not attached to a scene). Reliable project-wide = one
  `--check-only` per file (the on-demand batch scanner, `Ctrl+Shift+B`).

---

# Roadmap status

**Shipped** (full details in `DEVLOG.md`): the intel/autocomplete engine ·
type-aware chain + enum/`match` completion · traits · auto-save · preview tabs ·
settings + rebindable shortcuts · the typing-assistance batch · find/replace +
project search + go-to-def (F12) + rename (F2) · diagnostics (compiler + lint +
quick-fix + batch scan) · docs overlay (Alt+Home) · file-explorer tools ·
syntax-colour customization · multi-panel split editor groups.

**Forward-looking candidates:** `TODO.md`.

**Open follow-ups** (in `DEVLOG.md`): trait conformance check (Option B),
orphan/rename handling of dangling trait mirrors, a multi-panel drop-zone highlight,
and in-strip tab reorder by drag.
