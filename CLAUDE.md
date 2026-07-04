# This Godot Project

Minimalist multi-tab Godot script editor. Base = default Godot script editor; add fancy IDE features from VSCode + Jetbrains Rider: multi-tabs, better autocomplete, context-based recommendations, inline highlighted compile errors.

Customize features via settings panel where it makes sense.

Native, dark mode only.

---

# Knowledge base layout (read this first)

Project knowledge split across three in-repo, version-controlled files:

- **`CLAUDE.md`** (this file) — always-loaded durable context: project rules, architecture map, gotchas, diagnostics mechanism, standing decisions. Keep lean.
- **`DEVLOG.md`** — detailed dated implementation history (class/method/regex names, verification notes per feature). **Read on demand**
  for blow-by-blow on specific feature; skip otherwise.
- **`TODO.md`** — forward-looking candidate features (not started till discussed +
  planned).

**RULE: Never create external memory files** (e.g. `~/.claude/.../memory/`, `MEMORY.md`). All durable project knowledge stays in-repo — this file or `DEVLOG.md`. Decision made → add dated entry to `DEVLOG.md`; changes standing rule/decision → also update relevant section here.

---

# Git workflow

- **Never create branches in this project.** Work directly on `main`.
- **Auto-commit to `main` once full pipeline green.** After parse check → tests → build EXE all pass (per "order of operations" rule below), commit with concise message on what changed + why. Don't commit red/broken state — fix first, or tell user change wasn't committed.
- **Never push.** No `git push` — user pushes to remote manually.

---

# Rust (gdext) lib

Could evaluate rust as background lib for features here, at any point. This IDE project would build + provide rust layer, share minimal required access with other godot projects (not modify) — IDE project's responsibility.
Not recommended though: initial idea = expand gdscript only, native gdscript, no extra DLL work. If rust usage becomes strong alternative vs gdscript across all features below, evaluate adoption from start. Otherwise gdscript only — keep notes on how rust layer would work.

---

# Project rules — read and apply before any GDScript / Godot work

## GDScript Typing
Every variable must end up with concrete, non-`Variant` type. `:=` (inference) fine when right-hand side has known type; never use `:=` on a `Variant`-returning expression — it silently infers `Variant`. Use explicit `var x: T = expr` instead.

- OK: `var count := 0`, `var size := get_size()` (returns `int`), `var x: int = 0`
- ERROR: `var data := cfg.get("k")` (returns `Variant`) → `var data: int = cfg.get("k")`

Type Arrays and Dictionaries with concrete element types; prefer PackedArrays for Godot native types (SIMD support):

```gdscript
var my_array: Array[int]
var positions: PackedVector2Array       # PackedArray for native types (SIMD)
var my_dict: Dictionary[int, StringName]

# Inner typed collections are NOT yet supported:
# var x: Dictionary[int, Array[int]]    ← invalid
```

## No Hardcoded Strings
Never use hardcoded string literals for dictionary keys, input actions, signal names, theme overrides, or similar keys — use constant `StringName` values.

- RULE: Always pre-declare as `const K_NAME := &"name"` at file scope
- PATTERN: `data["name"]` → ERROR
- PATTERN: `const K_NAME := &"name"` + `data[K_NAME]` → OK

```gdscript
# ❌ WRONG — typo-prone, hard to refactor
Input.is_action_just_pressed("move_left")

# ✅ CORRECT — centralized StringName constant
Input.is_action_just_pressed(InputActions.MOVE_LEFT)
```

Signals stricter: reference them **directly** (`pressed.connect(cb)`, `pressed.emit()`) — never by name, not even as a `StringName`.

## SRP decoupling rule
Follow Single Responsibility Principle (SRP) — keep everything as decoupled as possible, all layers. No monolith classes or files. Data-oriented design where it makes sense.

**Why:** User considers this fundamental, non-negotiable project rule.
Monolithic classes violate this by accumulating responsibilities, creating tight coupling.

**How to apply:** Every class = one focused responsibility. Prefer composition (small objects held by coordinator) over monolithic god-objects. Classes work decoupled from each other — communicate through data/signals, not direct method calls where possible. Follow data-oriented patterns (separate data from logic, process arrays of data) where it makes sense. Applies to GDScript, Rust, any other layer. Never append new concern to existing class — create new focused class instead.

## Pre-build UI in scene files, not runtime from scripts
For easier UI visualization + customization, whenever it makes sense, build UI scenes and ref nodes using Godot unique access (the `%` mark), not scene-tree node paths.

---

# Validate after every change (headless parse check)

Run headless to catch syntax/parse errors after changes:

```powershell
C:\Users\User\Documents\Godot\exe\Godot_v4.6.1-stable_win64.exe --headless --editor --quit
```

**GOTCHA: `--editor --quit` can exit 0 _with_ script parse errors — check **stderr**, not just the exit code.** (See more headless gotchas below.)

Parse check necessary but **not sufficient** — pair with test suite (below). Change not done until both clean.

---

# Build the Windows EXE after changes — RULE: always, as the final step

Project is AI-driven; user rarely opens Godot editor and revision-tests against built executable. **ALWAYS rebuild the EXE as last step of any change touching app code/scenes/resources, so user can just reopen the app** and see latest result — they should never have to build it themselves or open Godot.

```powershell
build_exe.ps1            # release -> build\godot-ide.exe (single file, PCK embedded)
build_exe.ps1 -Debug     # debug build (keeps console/stderr)
```

Order of operations for every change: **parse check → tests → build EXE.** Only build once parse + tests green; if either fails, fix first — don't ship broken build, tell user it wasn't built. Don't *skip* the build when green either. Skip build entirely only for changes that can't affect running app (e.g. edits to `*.md`, `tests/`, or this file). Report build result (path + size) so user knows fresh EXE waiting.

Config lives in `export_presets.cfg` (committed). Output `build/` git-ignored. Build adds negligible tokens (one command, few output lines). **One-time prereq** (already satisfied): the `4.6.1.stable` export templates at `%APPDATA%\Godot\export_templates\4.6.1.stable\` (Godot → Editor → Manage Export Templates) — otherwise export fails with explicit "No export template found" error.

---

# Testing (in-repo runner) — RULE: run after every change

**Framework: our own** ~2-file runner under `tests/framework/` (no third-party dependency — fits pure-GDScript ethos; chosen over GdUnit4/GUT, see standing decisions). Discovers `tests/**/*_test.gd`, runs each suite, prints summary, exits 0 (all pass) / 1 (any failure or none found).

**Layout & convention (unify all tests here — no other pattern):**
- Suites live in `tests/unit/`; `tests/e2e/` holds multi-controller/real-dispatcher integration suites
  (e.g. driving `CodeEditorView._gui_input` with a synthetic `InputEventKey`, or wiring two+ controllers
  onto one view) — reach for it when a single `_try_*`/pure-helper call can't exercise the real
  precedence between features.
- One suite per source file: `tests/unit/<source>_test.gd`, headed `extends "res://tests/framework/test_case.gd"` (extend **by path**, NOT a `class_name` — so fresh checkout needs no editor pass for framework itself).
- Test methods named `test_<behavior>()`; override `before()/after()/before_test()/after_test()` for setup/teardown.
- Assertions are flat methods on the base (record into `_failures`, never abort): `assert_true/false`, `assert_eq/ne` (deep-compares arrays — a `Packed*`/typed array equals a matching literal), `assert_lt/gt`, `assert_null/not_null`, `assert_contains` (string⊃substring), `assert_has`/`assert_has_all` (container membership), `assert_size`, `assert_empty/not_empty`, `fail(msg)`.
- Tests that touch disk inject a temp path (e.g. `SessionStore.new("user://…test.cfg")`) and clean up in `after_test()` — never write into project tree or real `user://session.cfg`.
- **Bases** (extend closest fit): `test_case` (plain) · `settings_test_case` (isolates `Settings` autoload onto temp config) · `node_test_case` (+ `_mount(node)` into tree so `_ready` runs) · `temp_dir_test_case` (throwaway `.gd` tree on disk). **If a suite overrides `before_test()`/`after_test()`, it MUST call `super.before_test()`/`super.after_test()`** (first thing, per each base's own doc comment) — skipping it silently leaves `Settings` pointed at the real config instead of the isolated temp one, so a toggle read defaults to whatever the live project settings happen to hold instead of the test's expected default (bit us: a forgotten `super.before_test()` made `AUTO_TYPE_BY_VALUE` read as disabled).
- **Async/e2e:** test may be a coroutine — runner `await`s it. Use `await _await_frames(n)` for deferred (`call_deferred`/`text_changed`) work and `await _await_until(predicate, ms)` for threaded/subprocess work (e.g. `GdScriptChecker`). Real completion options only populate after genuine `request_code_completion(true)` trigger (see `completion_e2e_test`), not bare `apply()`+`update_code_completion_options()`.

**Run (the gate):**
```powershell
tests\run_tests.ps1               # whole suite
tests\run_tests.ps1 gd_linter     # only suites whose path contains "gd_linter"
```
Exit codes: **0 = all pass · 1 = any failure (or no tests found).** Wrapper runs `tests/test_main.tscn` as **scene** (`--headless --path . res://tests/test_main.tscn`) — NOT `-s` — so project's autoloads (`Settings`) are live during tests. Sets `GODOT_BIN` if unset, forwards filter via `-- <substr>`.

**THE RULE — after ANY change:** run fast unit suite **plus** any tests covering area you touched; run **full** suite (`tests\run_tests.ps1`) before declaring feature done. Change not complete until tests pass.

**ALWAYS add tests with the change — non-negotiable:**
- **New feature →** add (or extend) its `<source>_test.gd` suite covering new behaviour. Feature without tests is not done.
- **Bug fix →** first add **regression test** that reproduces bug (should fail against old code), then make it pass with fix. Name it for scenario so bug can't silently come back.

Goal is full coverage, reached incrementally — pure-logic layer covered;
Settings-backed stores, controllers, and UI/e2e are remaining backfill (see `DEVLOG.md` for blocker each needs).

**GOTCHA:** runner framework needs no class cache, but test referencing project `class_name` (e.g. `SpacingFormatter`) does — like app itself. Fresh checkout / after adding new `class_name`, run `--editor --quit` once to refresh `.godot/global_script_class_cache.cfg`, else those suites fail to load. Scene whose root script fails to parse **hangs** (never quits) — keep runner parse-clean.

**GOTCHA (runner limit):** GDScript runtime error inside test (e.g. null method call) isn't catchable — aborts test method, so write **assertion-driven** tests and avoid unguarded ops that hard-error. Runner counts assertions and **fails any test that ran zero** (catches early-abort/empty tests), but crash *after* first assert can still slip through — so also scan stderr for `SCRIPT ERROR` when running. Node-based tests must mount via `node_test_case._mount` (attaches to runner, not busy Window root).

---

# Architecture map (current)

Standalone Godot 4.6 app; **pure GDScript**; code intelligence is our **own in-process introspection engine** (no LSP — see standing decisions). SRP-decoupled: downward calls, upward signals; controllers never call each other — `main/editor_shell.gd` is only coordinator.

- `core/` — `Settings` autoload (ConfigFile) + key constants; shortcut system (`ShortcutActions`/`ShortcutDefaults`/`ShortcutRegistry`); `SessionStore`; `SyntaxColorStore`; per-path file-tree stores (`HiddenPathsStore`, `FolderColorStore`, `FileIconStore` = per-file emoji icon, `TabLabelModeStore` = per-file tab label mode); `DebugLog`. 
- `theme/` — `ThemeProvider` (Rider/Darcula-inspired dark palette), `GdScriptHighlighterFactory`, `SyntaxColors` resolver, `diagnostic_icons`.
- `documents/` — `EditorDocument` (data), `DocumentStore` (open-set source of truth), `DocumentSaver` (file write).
- `intel/` — completion/intel engine (all runtime introspection, synchronous, no editor): `ClassDbIndex`, `BuiltinTypeMembers`, `ProjectClassIndex`, `DocumentScanner`, `TypeResolver`, `CompletionEngine` (orchestrator; also `native_symbol_at` → engine-doc target for F12/hover), `CompletionItem` (+ mapper), `variant_type_names`, engine-docs model (`doc_xml_source` parses bundled Godot doc XML into `class_doc_page` / `class_member_doc`), trait parsing (`trait_block` / `trait_block_parser` / `trait_index`).
- `features/` — controllers (Nodes) + pure helpers: completion, auto-save, auto-type, auto-format/spacing, find/search, diagnostics (`gdscript_checker`, `diagnostic_parser`, `gd_linter`, `shadow_lint`, `member_collision` = same-class duplicate-member error, `diagnostics_controller`, `quick_fix` / `signal_call_fix`, `trait_collision`, `project_diagnostics_runner`), traits (`trait_mirror` / `trait_sync` / `trait_controller`), sugar (`match_fill`, `dict_key_fill` = intelligent enum-keyed Dictionary entry, `new_line_sugar` (incl. typed `ret` → `return <default>`), `enum_strenum_convert`, `var_value_sugar` + `vector_literal_sugar`, string-enum, `override_method_source` = virtual-method override stubs, `postfix_template` = `expr.if`→`if expr:` postfix completion, return-type forcing: `return_type_sugar` / `return_defaults` / `return_inserter` / `return_type_catalog` + customizable picker layout `return_type_layout` / `return_type_layout_store`), `tab_label_formatter` = composes tab title from file's emoji icon + per-file label mode (icon/name/both/icon+initials), `editor_group_tree`, engine-doc rendering (`doc_markup` = Godot doc-markup→RichTextLabel BBCode, `doc_page_render` → doc-tab BBCode, `symbol_card` → engine-symbol hover BBCode, `local_symbol_card` → hover type card for local var/const/parameter or project member, `signature_label` → parameter-hint BBCode), doc-comment rich-text (`doc_comment_markup` / `doc_comment_segment`, rendered by `ui/doc_comment_renderer`).
- `ui/` — `CodeEditorView` (a `CodeEdit` per doc) + its draw-only overlays (`doc_comment_renderer`, `inlay_hint_renderer` = end-of-line `: Type` on inferred decls, `ctrl_link_overlay` = Ctrl-hover go-to-def underline); `DocPageView` (read-only rich-text doc tab), `SettingsView` (interactive Settings/shortcuts tab, hosted like a doc-page tab under synthetic `godot-settings://Settings` path — `Ctrl+,` opens/focuses it as a tab, not a popup), `EditorGroup` (split-panel leaf), `TabStrip` (opt-in in-strip reorder via `set_reorderable`), `ProjectFileTree`, `StatusBar`; panels (`find_bar`, `search_panel`, `problems_panel`, `docs_overlay`, `strenum_panel` = hideable strenum-files dock, `signature_help` = floating parameter hint); dialogs (`PopupWindow` base + rename / file-name / color-picker / icon-picker = emoji palette + paste field / return-type-list editor, latter's `Tree` backed by drag-and-drop `ReturnTypeTree` subclass); context menus (tab = pin/close + per-file emoji icon + "Tab Label" mode submenu / file / editor / quick-fix / return-type picker).
- `main/` — `editor_shell.gd` / `.tscn`: thin coordinator (`run/main_scene`).

**Code intelligence behaviour:** members resolve up `extends` chain (user → user → … → ClassDB; `class_name` with no `extends` defaults to `RefCounted`). Source comes from **live open buffers** via a text provider, so unsaved edits complete immediately. Member access resolves receiver as a **chain**, hop-by-hop, to final type's members.

**Startup:** opens `EditorShell.DEFAULT_PROJECT_DIR` and restores previous session (open files, active tab, per-file caret, and split layout).

**Default shortcuts** (all rebindable in settings): `Ctrl+S` save · `Ctrl+O` open · `Ctrl+,` settings · `Ctrl+F` find/replace · `Ctrl+Shift+F` project search · `Ctrl+Space` force completion · `F12` go-to-def · `F2` rename · `Ctrl+.` quick-fix / context action · `Ctrl+Shift+M` problems panel · `Ctrl+Shift+B` project scan · `Alt+Home` docs overlay (`Esc` closes) · `Ctrl+Shift+E` strenum panel · `Ctrl+/` (or double-tap `Ctrl`) toggle line/block comment · `Alt+Left`/`Alt+Right` navigate back/forward · `Alt+Up`/`Alt+Down` move line/selection up/down. Also: **Ctrl+click** an identifier to go to its definition (hardcoded mouse gesture, not a rebindable action — underlines on Ctrl-hover).

---

# Standing decisions (the "why" — don't re-litigate)

- **No LSP; our own in-process intel engine.** Requiring a separate running editor defeats a *standalone* app, and `GDScriptLanguage::complete_code` is editor-only C++, not exposed to GDScript/GDExtension. Use runtime `ClassDB` introspection instead (confirmed available in a non-editor runtime). _Reference:_ Godot 4's LSP is **raw TCP + Content-Length framing** (not WebSocket; that was Godot 3), hosted by `--editor --headless` on `127.0.0.1:6005` — chose not to depend on it.
- **`struct` = plain GDScript classes** (no struct keyword, no Dictionary masking). A Dictionary backend gives no value-semantics advantage (both are reference types) and adds a huge `p.x` ↔ `p[&"x"]` masking burden. A `class_name` with typed `var` fields gives `p.x` + autocomplete + type-safety natively. Masking is dropped / off critical path.
- **Traits = synced `#region` mixins** (NOT interfaces — they share concrete code, no conformance contract). A trait is defined as `#region @trait Name … #endregion`; **several definitions may share one file** (chosen layout — index keys by trait name, sync re-propagates all on save; `(from res://path.gd)` mirror reference is file-level, so a source-jump lands on the file). Implementers carry a **read-only mirror** headed `#region @trait Name (from res://path.gd)`. Saving definition file re-syncs every mirror project-wide. Pure GDScript (regions are comments); all magic is IDE-side. Gated by `editor/traits_enabled`.
- **String-enums = one standalone `class_name` file each, under a `strenum/` folder at project root** (`Direction.south`, `Quality.rare` — called directly by name). Detection is **folder-based**: a `class_name` file whose path is under `<root>/strenum` is a strenum (`ProjectClassIndex._strenum_dir`); content doesn't matter. Value = `to_snake_case(Enum) + "_" + to_snake_case(member)` (leaf-prefixed, collision-safe). Because a strenum is just a normal `class_name` with `const X: StringName` members, `Quality.rare` resolves through the **generic class-member path** — "strenum-ness" only drives syntax colour, return-type picker, argument binding/lint, and panel. The `strenum Name: a, b` sugar is one-way and now **creates the file**: Enter removes the sugar line and shell writes `strenum/<name>.gd` (`StringEnumExpander.expand` body), opening it in strenum panel (below). A `StringName` value can never *be* a type, so constraint is IDE-side only: a parameter named like a strenum (case-insensitive class-name match) — or carrying a `## @strenum param: Quality` doc-comment hint — drives call-argument **autocomplete** and a **validator lint** (`features/strenum_arg_lint.gd`) flagging a wrong-enum / non-member argument (conservative — only clear strenum references). **The strenum panel** (`ui/strenum_panel.gd`, `Ctrl+Shift+E` / F12 on a strenum) is a hideable bottom dock holding a dedicated `EditorGroup` (one editable, non-closable, reorderable tab per `strenum/*.gd`); it lives outside the split tree, so shell's cross-group lookups (`_group_of`) and save/highlight loops (`_managed_groups`) are strenum-group-aware, and focusing it never hijacks `_active_group`. The **inner-class container form** (`Enums.Quality.Rare`) was **removed** — don't reintroduce it; old projects using it must convert manually. See `DEVLOG.md` 2026-06-22.
- **Engine docs = bundled Godot doc XML (full prose), rich-text tabs.** F12 on an engine symbol with no project source (engine class, **builtin type** `String`/`Vector2`, or a global `print`/`sin`) opens a read-only **rich-text** documentation tab (`DocPageView`, BBCode); hovering shows a prose card (`SymbolCard`). Runtime binary carries **no doc prose** (confirmed: `--doctool` exports empty `<description>`s) and ClassDB has **no builtin/Variant or global** entries — so docs are the authored XML from the Godot source repo (`4.6.1-stable`), bundled flat under `res://docs/classes/` (~1058 files, packed via `export_presets.cfg` `include_filter`). `DocXmlSource` parses one class on demand; `native_symbol_at` resolves to the **declaring** class and covers builtins/globals. To refresh for a new Godot version: blobless sparse-clone the repo's `doc/classes` + `modules/*/doc_classes` at the tag, flatten in. See `DEVLOG.md` 2026-06-20 (v2). _(v1 was ClassDB-only/structure-only — superseded; don't reintroduce.)_
- **Functions are forced to an explicit return type** (gated by `editor/force_return_type`, default on): the `f` sugar emits `-> void` and a hand-typed `func ...():` header gains `-> void` on Enter (`ReturnTypeSugar` + `_try_add_return_type`). Right-clicking the return-type token overrides the whole context menu with a **types-only** picker (`ReturnTypeMenu`, list from `ReturnTypeCatalog`: void → builtins minus `Variant` → file enums → project classes → strenums); a pick swaps `-> Type` and seeds a `return <default>` (`ReturnDefaults` / `ReturnInserter`) when body has none. A picked **strenum maps to the `StringName` type** (a strenum can't be a real type — same IDE-side-only constraint as strenum decision above). Picker list is **user-customizable** (Settings → "Customize return-type list…"): a persisted *layout* (`ReturnTypeLayout` + `ReturnTypeLayoutStore`, JSON in Settings) reorders entries and gathers types into named **groups** (rendered as submenus); category placeholders (`@enums`/`@classes`/`@strenums`) expand to live items. Default layout = old flat order, so behaviour is unchanged until customized. Editor (`ReturnTypeListDialog`) supports **drag-and-drop** via a `Tree` subclass (`ReturnTypeTree`): drag one or more selected rows to reorder, drop onto a group to gather them in, drop onto a bare leaf to wrap both into a new group; a group row's tooltip lists its contents without expanding it. `ReturnTypeLayout.move_leaves`/`move_group` are the pure ops behind every drop (value-based re-location, not index-shift arithmetic — tokens are unique). See `DEVLOG.md` 2026-06-21.
- **Rust (gdext) deferred.** GDScript-only unless a feature makes a Rust layer a strong necessity; keep notes on how a Rust layer *would* work meanwhile.
- **Typing transforms rejected as unsafe** (don't rebuild without a new trigger key): `=`→`+` and `8`→`*` (collide with assignment / the digit 8), and `1`→`!` (a bare `1` is valid wherever unary `!` fits). Only safe input-shifting subset ships (`7`→`&&`, `\`→`||`, default off).
- **Call-site parameter-name inlay hints rejected** (don't rebuild without a new rendering mechanism): positional `paramName:` hints need editor to reserve horizontal space so text reflows; `CodeEdit` has no inlay API and our overlays are draw-only, so a mid-line hint paints *over* argument text. Signature help already shows param names while caret is inside call. See `DEVLOG.md` 2026-06-22.
- **Testing = our own in-repo runner** (`tests/framework/`), chosen over GdUnit4 and GUT — don't re-litigate. We trialled GdUnit4 first; for a pure-logic suite it was heavyweight (a large vendored addon against project's no-deps ethos) and fought Godot 4.6 (its `runtest.cmd` passes `--remote-debug tcp://127.0.0.1:0` — port 0 is rejected — and v6 refuses headless without `--ignoreHeadlessMode`, and a missing class cache hard-failed discovery). A ~2-file runner covers everything we test with zero dependency. Tests run as a **scene**, so `Settings` autoload is live (sidesteps the `--script`-no-autoloads trap). Revisit only if UI/e2e needs outgrow a hand-rolled harness (input simulation, mocking) — then reassess a framework. See Testing section above.

---

# Gotchas & hard-won lessons

**Validation / headless**
- `--editor --quit` can exit 0 *with* parse errors — check **stderr**, not just the exit code.
- After adding a new `class_name`, run `--editor --quit` once to refresh `.godot/global_script_class_cache.cfg`, else game runs (and any `*_test.gd` that references that class) fail to find it.
- Run tests via `tests\run_tests.ps1` (the in-repo runner; see Testing section). It runs `tests/test_main.tscn` as a **scene** so autoloads are live; exit 0 = pass, 1 = failure/none-found.
- `--script` runs do NOT register autoload globals (`Settings`) — any class referencing an autoload fails to compile there. Verify autoload-dependent code via a normal scene run (`exe --path <proj> res://scene.tscn`), not `--script`.
- A headless run that "hangs" is usually a scene whose root **script failed to load** → `_ready` never runs → nothing calls `quit()`. Suspect a parse error (check stderr) before suspecting deadlock.
- Verify rendering by snapshotting a real frame: `get_viewport().get_texture().get_image().save_png(...)`.
- **In this tool's non-interactive PowerShell, a bare `& nativeExe ...` call is unreliable** — it has silently no-op'ed (zero output, `$LASTEXITCODE` unset, output file untouched, no visible error) on a command that works fine run directly. `build_exe.ps1` invokes Godot via `Start-Process -PassThru -Wait` with explicit `-RedirectStandardOutput`/`-RedirectStandardError` file paths instead, which reliably returns `.ExitCode`. Prefer that pattern for any new script that shells out to a native exe here. (See `DEVLOG.md` 2026-06-20, "Fix: unreliable `build_exe.ps1` success/failure reporting".)

**GDScript / typing**
- `editor_shell.gd` has **no `class_name`**, so a var typed `Control` makes every `shell._x` access a `Variant` → `var d := shell._x.foo()` is a parse error (`:=` on Variant). Use explicit `var d: T = …`.
- GDScript **lambdas capture locals by value** — `signal.connect(func(): got = true)` never updates an outer local; use a **member** var (captured via `self`) for signal flags in tests.
- A helper returning untyped `Array` makes `arr[i]` a Variant → `:=` on an expression using it fails to infer. Return a typed `PackedStringArray` / `Array[T]`. 
- Pass `Array[String]` (not `PackedStringArray`) when a helper appends to a list **by reference** — packed arrays are copy-on-write and appends may not propagate.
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
- CodeEdit's `caret_changed` (and so `CodeEditorView.line_left`) does **not** fire synchronously
  from a scripted `set_caret_line`/`set_caret_column` — confirmed empirically (headless probe) to
  land on the **next** `process_frame`. A test driving a real caret move needs `await
  _await_frames(1)` (or more) before a `line_left`-connected listener has run; calling a controller's
  `on_line_left`/handler directly (bypassing the signal) is still the simpler default when only that
  one handler's logic is under test.
- **Register `#` as a comment delimiter** (`add_comment_delimiter("#", "")` in
  `CodeEditorView._configure`). The syntax highlighter only *colours* comments; it does
  NOT feed CodeEdit's own region tracking. Without the delimiter, quotes/apostrophes
  inside `#` comments (e.g. `that's`, a `&"..."` in a docstring) are parsed as real string
  delimiters, so `is_in_string` is wrongly `>= 0` for every line below — and CodeEdit
  **auto-wraps all completion options in quotes** (types shown as `"Attribute"`). Default
  string delimiters `'`/`"` already exist; only the comment one was missing.
- Typing `:` does NOT re-trigger completion on its own; `_maybe_autocomplete` only fires on
  `.`/`=`/word chars. For type-hint slots it explicitly re-requests on `:` (gated by
  `_re_type_hint_colon`) so a stale popup is replaced by types-only.
- RMB is handled in `CodeEditorView._gui_input`; `context_menu_enabled = false`
  disables CodeEdit's built-in menu in favour of ours. Mouse **motion** + ctrl-click are also handled
  there (Ctrl-hover go-to-def); a draw-only overlay child draws the underline (see the overlay pattern
  in `doc_comment_renderer` / `inlay_hint_renderer` / `ctrl_link_overlay`: `mouse_filter = IGNORE`,
  `PRESET_FULL_RECT`, redraw on caret/scroll/resize/text).
- **`CodeEdit.get_rect_at_line_column` returns a `Rect2i`** (integer) — `rect.position` is `Vector2i`, so
  `get_global_transform() * rect.position` is a **parse error** (`Transform2D * Vector2i`). Wrap it:
  `transform * Vector2(rect.position)`. (Bit us positioning the signature-help popup; the post-edit
  stderr scan caught the shell parse-fail while pure tests still passed.)
- A plain `Window` has **no built-in Escape-to-close** — extend
  `ui/popup_window.gd` (`PopupWindow`).
- **`TabBar` has NO per-tab font-colour API** (only `set_tab_title`/`set_tab_icon`/…). To show a
  per-tab colour (e.g. a file's `class_name` colour) use a tinted **swatch icon** via
  `set_tab_icon`, not the title text. (The file panel is a `Tree`, which *does* support per-row
  `set_custom_color`.) See `TabStrip`/`ProjectFileTree` class-colour tinting.
- `wrap_controls = true` sizes a `Window` to its content's **combined minimum
  size** — a tall, variable-height child (e.g. a `ColorPicker` with its
  swatches/sliders) can stretch the window past the app edge, pushing a button row
  off-screen. Keep `wrap_controls = false` + an explicit size clamped to
  `get_tree().root.size`, and put the tall control in a `ScrollContainer`.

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
- Same applies to `Tree`: `get_item_at_position` / `get_drop_section_at_position` are
  position-derived and equally unreliable headless. Split a `Tree` subclass's
  `_can_drop_data`/`_drop_data` into a thin position-resolving wrapper plus a pure
  `_can_drop_at(target_item, data)` / `_drop_at(target_item, data, section)` so tests
  drive the dispatch logic directly with hand-built `TreeItem`s (see
  `ui/return_type_tree.gd` / `tests/unit/return_type_tree_test.gd`).
- `Control.set_drag_preview()` asserts `gui_is_dragging()` — calling it (even indirectly,
  via `_get_drag_data`) outside a real, engine-initiated drag throws `ERROR: Condition
  "!get_viewport()->gui_is_dragging()" is true.` to stderr (tests still report PASS — the
  runner can't catch a non-GDScript engine error — so this only shows up by scanning
  stderr). Split the payload-gathering logic into its own method (no preview call) and
  have `_get_drag_data` be the thin wrapper that also sets the preview, so tests can call
  the gathering method directly without touching `set_drag_preview` at all.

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
- **Shadowed-name ERRORS** (`features/shadow_lint.gd`, `ShadowLint`) are a separate
  in-process lint (gated by `editor/shadow_errors`): a `var`/`const`/param/for-var whose
  name collides with a base-class member (`extends` chain via ClassDB) or a global
  identifier — Godot only *warns* on these, we raise them to red. Its own merged source
  (`_shadow`) in `DiagnosticsController`, parallel to the lint/trait sources.
- **Duplicate-member ERRORS** (`features/member_collision.gd`, `MemberCollision`) are another
  in-process lint (gated by `editor/duplicate_members`): two members declared with the **same name
  in the same class scope** (e.g. `var foo` + `func foo()`) — flagged on the *later* declaration.
  Indent-based scope walk (root = column-0 members; each inner `class X:` body is its own scope);
  only *direct* members count, so a `var` local inside a `func` body never false-collides. Uses
  `DocumentScanner.member_decl_at_line` (kind+name). Its own merged source (`_duplicate`) in
  `DiagnosticsController`, parallel to `_shadow`.
- **Project-wide scan via `--editor --quit` is unreliable** (doesn't report parse
  errors for loose `.gd` not attached to a scene). Reliable project-wide = one
  `--check-only` per file (the on-demand batch scanner, `Ctrl+Shift+B`).

---

# Roadmap status

**Shipped** (full details in `DEVLOG.md`): the intel/autocomplete engine ·
type-aware chain + enum/`match` completion · traits · auto-save · preview tabs ·
settings + rebindable shortcuts · the typing-assistance batch · find/replace +
project search + go-to-def (F12) + rename (F2) · diagnostics (compiler + lint +
quick-fix + batch scan) · docs overlay (Alt+Home) · engine documentation (F12 →
bundled-prose rich-text doc tab + hover doc card; classes/builtins/globals) · file-explorer tools ·
syntax-colour customization · multi-panel split editor groups · **hover type cards** (local
var/const/param + project member, with `##` doc-comment prose) · **inlay type hints** (inferred decls) ·
**Ctrl-hover/click go-to-definition** · **signature help** (param hints in calls; GDScript-source funcs) ·
**intelligent enum-keyed Dictionary entry** (Enter-scaffold of `Enum.` keys + member popup, auto ` : ` value separator, right-click "Fill all enum keys") ·
**override / virtual-method completion** (class-body stubs for `_ready`/`_process`/… from the native ancestor) ·
**postfix completion** (`expr.if`→`if expr:`, for/while/var/not/return/match/print/notnull) ·
**`await ` signal completion** (signals + `create_timer().timeout`) · **typed `ret`** (seeds `return <default>` from the func's `-> T`) ·
**per-file emoji icons + customizable tab labels** (right-click a tab → "Set Icon…" emoji picker; per-file "Tab Label" mode = icon/name/both/icon+initials; icon shows on tab + file tree) ·
in-repo test harness + pure-logic-core unit suite (see Testing section).

**Forward-looking candidates:** `TODO.md`.

**Open follow-ups** (in `DEVLOG.md`): trait conformance check (Option B),
orphan/rename handling of dangling trait mirrors, a multi-panel drop-zone highlight,
in-strip tab reorder by drag, and **engine-method signature help** (signature_at covers
only GDScript-source functions; engine methods would need ClassDB `MethodInfo` args).
