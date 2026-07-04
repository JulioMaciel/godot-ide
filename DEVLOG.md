# DEVLOG — implementation history & decisions

This file is the detailed, dated implementation log for the project. It was split
out of `CLAUDE.md` so the always-loaded agent context stays lean.

- **`CLAUDE.md`** holds the durable, always-needed context: project rules, the
  architecture map, gotchas, the diagnostics mechanism, and standing decisions.
- **This file** holds the blow-by-blow narrative of *how* each feature was built
  (class/method/regex names, verification notes). Read it on demand when you need
  deep history on a specific feature — you do **not** need it for every task; the
  code is the source of truth and this is its annotated changelog.
- It stays **in-repo and version-controlled** (same KB-in-repo goal as before),
  just not injected into every session.

Entries are append-only and dated. Newest decisions may supersede older ones —
when in doubt, `CLAUDE.md` reflects the current standing decision.

---

## 2026-07-04 — Contextual ligatures for the code font

**Why.** User asked for Godot's own "contextual ligatures" script-editor feature (`->`, `!=`, `>=`
rendered as joined glyphs), toggleable in Settings. Found the app had **no monospace font at all**
— `ThemeProvider.build_theme()` only set `default_font_size`; `CodeEditorView` had zero font
overrides and just inherited the engine's built-in default UI font. Ligatures are OpenType glyph
substitutions (`calt`/`liga` tags) baked into a specific font's tables — toggling those tags on a
font that has no ligature glyphs is a no-op. Godot's own editor gets this from its bundled code
font, JetBrains Mono (confirmed via `docs/classes/EditorSettings.xml:926-929`), so bundled the same
font here rather than reach for a `SystemFont` + whatever happens to be installed.

**What.** `theme/fonts/JetBrainsMono-Regular.ttf` (SIL OFL 1.1, `theme/fonts/NOTICE.md`) copied in
from a local Rider JBR install (Godot itself ships the same font — no network fetch needed).
`ThemeProvider.build_theme(font_size, ligatures_enabled)` now also builds a `FontVariation` wrapping
that font, with `opentype_features` set explicitly both ways (`{"calt":1,"liga":1}` on, `{"calt":0,
"liga":0}` off — explicit off, not just an absent override, since HarfBuzz shapes `calt`/`liga` on
by default) and applies it via `theme.set_font(&"font", &"CodeEdit", ...)` — a **theme-type**
override, so every `CodeEditorView` (they all extend `CodeEdit`) picks it up automatically with zero
changes to `ui/code_editor_view.gd`. New setting `SettingsKeys.CONTEXTUAL_LIGATURES` (default on),
row added to `SettingsView` next to "Font size"; `editor_shell.gd`'s `_apply_theme()`/
`_on_setting_changed` wired the same way `FONT_SIZE` already was (full theme rebuild on change).

New suite `tests/unit/theme_provider_test.gd` (first for `theme_provider.gd`) asserts the built
`Theme`'s `CodeEdit` font override is a `FontVariation` with `calt`/`liga` at 1 or 0 per the flag,
and that font size still applies. Tried to also headlessly screenshot the rendered glyphs for a
visual check — `--headless` uses the dummy rendering driver, so `get_viewport().get_texture()`
returns null and the attempt errors out before it can call `quit()`, hanging the process (same
"script error mid-`_ready` never reaches quit" trap as the parse-check gotcha, just from a runtime
error instead of a parse one). Killed it, cleaned up the scratch scene/script, and left visual
confirmation to running the built app.

Full suite (699) green; parse clean; EXE rebuilt.

## 2026-07-04 — Auto-type assist flips from explicit type to `:=` inference

**Why.** `AutoTypeController` (on line-leave) and `VarValueSugar` (the `var n 9` shorthand) both
force-expanded a declaration to an explicit `: Type =` form. That's backwards from the project's own
style — CLAUDE.md's typing rule already treats `:=` as fine whenever the RHS has a known type, and
`INLAY_TYPE_HINTS` already shows the resolved type as a ghost hint next to a `:=` decl — so the tool
was fighting its own inlay-hint feature by writing the verbose form into source moments after the hint
would've shown it for free. User asked to flip both to `:=`; confirmed scope as feature-behavior only
(no mass reformat of this repo's own `.gd` files) and to drop the "Add explicit type" quick-fix entry
rather than keep it as an escape hatch.

**Mechanism.** `CompletionEngine._re_untyped_decl` (matches both `:=` and `=`) stays, still driving
`inferred_decl_type` for the inlay hint. A new `_re_untyped_assign` matches **only** the plain
`NAME = RHS` form (mirrors `QuickFix._re_untyped`'s `=(?!=)` shape, which naturally excludes `:=`
since the character right after the name isn't `=`). `rewrite_untyped_declaration` now uses that
narrower regex and emits `"NAME := RHS"` instead of `"NAME: Type = RHS"` — a line already written as
`:=` no longer matches at all, so it's left alone. `VarValueSugar.rewrite`'s output template dropped
the type field the same way (`var n 9` → `var n := 9`); the classifier still computes a type
internally to validate the token, it's just not written to source anymore.

**Correctness fix caught along the way.** A few curated builtin members (`Dictionary.get`,
`Array.pop_back/pop_front/pop_at/reduce/max/min/pick_random/find_key/get_or_add` —
`intel/builtin_type_members.gd:69-78`) resolve to the literal type `"Variant"`. Under the old explicit-
type output that became `: Variant =` (ugly but caught by `gd_linter`'s general `_re_variant` rule).
Under `:=`-only output it would've become `var data := cfg.get("k")` — which `_re_get_infer` only
catches for the `.get(` shape specifically, so `.pop_back()`/`.max()`/etc. would've slipped through
**unflagged**, silently violating the "never `:=` on Variant" rule. Fixed by having `infer_type` treat
a resolved `"Variant"` the same as unresolved (`""`) everywhere, not just in the new write path.

**Removed:** the "Add explicit type" quick-fix (Ctrl+.) entry in `main/editor_shell.gd`'s
`_collect_quick_fixes` — only "Use ':=' inference" (`QuickFix.to_inferred_assign`) remains for an
untyped decl.

**Test:** updated `tests/unit/completion_engine_test.gd`, `tests/unit/auto_type_controller_test.gd`,
`tests/unit/var_value_sugar_test.gd`, `tests/unit/code_editor_typing_test.gd`,
`tests/e2e/auto_type_line_left_ordering_test.gd`, `tests/e2e/gui_input_dispatch_test.gd`; added a new
Variant-guard regression test in `completion_engine_test.gd`. Supersedes the "DONE — auto type-by-value"
entry further below (explicit-type output is no longer produced automatically).

---

## 2026-07-03 — Settings panel → Settings tab

**Why.** The user wanted Settings opened as a tab in the editor's own tab/group system (VSCode-style),
not a floating popup `Window`.

**Mechanism — follows the `DocPageView`/`godot-doc://` precedent, but as a single global tab.**
`ui/settings_panel.gd` (`SettingsPanel extends PopupWindow`) is deleted; its `_build()`/row-builder
content moved verbatim into new `ui/settings_view.gd` (`SettingsView extends PanelContainer`, same
shape as `DocPageView`), since none of that content was actually Window-dependent (only
`title`/`min_size`/`wrap_controls`/`close_requested` were dropped). It's addressed by the fixed
synthetic path `main/editor_shell.gd`'s `SETTINGS_PATH := "godot-settings://Settings"` — the trailing
segment deliberately doubles as the tab title via `EditorDocument.display_name()`, so `TabStrip` needs
no special-casing. `Ctrl+,` (`_open_settings`) now does the same dedup-open as `_open_doc_tab`:
`_tree.has_path(SETTINGS_PATH)` → focus the existing tab; else `_active_group.store.open(...)`.

`EditorGroup` gained a third parallel dict `settings_views: Dictionary[String, SettingsView]` +
`active_settings_view`, alongside `views`/`doc_views` (`has()`/`is_empty()` now OR/AND all three — kept
as a separate typed dict rather than a generalized one, since GDScript forbids `Variant`-typed
collections). The tab is **ephemeral**, like doc-page tabs: a fresh `SettingsView` is built on open and
freed on close (no more permanent hidden child), and it's excluded from indexing/diagnostics/auto-save/
session-persistence/nav-history/Reopen-Closed-Tab the same way — `_is_doc_path` grew a sibling
`_is_settings_path` and both are covered by a new `_is_synthetic_path` used at every one of those call
sites. **It does not reopen after an app restart** (intentional — same as doc-page tabs).

`ui/popup_window.gd` is untouched — still used by 5 other dialogs (rename/file-name/color-picker/
icon-picker/return-type-list).

**Test:** `tests/unit/editor_group_test.gd` (new) covers `has()`/`is_empty()` across all three dicts —
previously untested even for the two-dict case.

---

## 2026-06-22 — Per-file emoji icons + customizable tab labels

**Why.** The user wanted to attach an icon to any file and have it show on its tab and in the file
panel — but with "no custom png or svg, just the default ones accepted on most web textfields" (i.e.
**emoji**), set from the tab's right-click menu. They also wanted to choose, **per tab**, how the
label is composed: icon-only, name-only, both, or icon + a shortened name. The script editor itself is
left untouched for now.

**Mechanism — emoji as label text, no Texture.** No custom asset pipeline: the app uses Godot's
built-in default font (no `default_font` in `theme/theme_provider.gd`), and the existing `📌`/`•` tab
markers already proved emoji render as plain text. So an icon is just an emoji **string prefixed into
the label** — tabs and the `Tree` both render it. The class-colour swatch (`set_tab_icon`) is
untouched; the emoji lives in the title text alongside it.

**Persistence (mirrors `FolderColorStore`).** Two static, Settings-backed stores under the `file_tree`
section: `core/file_icon_store.gd` (`FileIconStore`, key `file_icons` → JSON path→emoji) and
`core/tab_label_mode_store.gd` (`TabLabelModeStore`, key `tab_label_modes` → JSON path→mode int;
default `TabLabelFormatter.Mode.BOTH`). Both expose `rename(src,dest)` so a file move/rename keeps its
icon + mode attached; the shell calls them in `_relocate_file` (migrate) and `_delete_file` (clear).
New keys added to `SettingsKeys` (`FILE_ICONS`, `TAB_LABEL_MODES`).

**Pure label composer.** `features/tab_label_formatter.gd` (`TabLabelFormatter`) owns the label `Mode`
enum (`NAME`/`ICON`/`BOTH`/`ICON_SHORT`) and is the single source of truth for the title string:
`compose(name, icon, mode, pinned, modified)` builds the label portion per mode (icon-requiring modes
fall back to the full name when no icon is set, so a tab is never blank) then prepends the `📌`/`•`
markers (modified outermost, matching the old ordering). `initials(name)` makes the "short name" =
snake_case / case-boundary initials, lowercased (`player_controller`→`pc`, `EditorShell`→`es`,
`main`→`m`). Pure (no Settings/UI), so it's unit-tested directly.

**UI.** `ui/icon_picker_dialog.gd` (`IconPickerDialog`, extends `PopupWindow`, mirrors
`FileNameDialog`/`ColorPickerDialog`): a grid of curated code-relevant emoji buttons (`PALETTE`) that
fill a `LineEdit` you can also type/paste into (Win+. ), capped at 8 chars; emits `submitted(icon)`.
`TabContextMenu` gained `SET_ICON`/`REMOVE_ICON` (Remove only shown when an icon exists) and a **"Tab
Label" submenu** — a child `PopupMenu` (`add_submenu_node_item`) of four `add_radio_check_item`s with
the file's current mode checked; submenu ids are `LABEL_*` actions forwarded through `action_chosen`
(`TabContextMenu.mode_for(action)` maps them to `TabLabelFormatter.Mode`).

**Rendering.** `TabStrip._title_for` now delegates to `TabLabelFormatter.compose(...)`, reading
`FileIconStore.icon_of` + `TabLabelModeStore.mode_of` statically (as `ProjectFileTree` reads
`FolderColorStore`); new `refresh_title(doc)` re-applies it after an icon/mode change (`update_modified`
now just calls it). `ProjectFileTree` prefixes the icon onto leaf text in `_populate` (via `_leaf_text`)
and gained an in-place `relabel()` (mirrors `recolor()`) that re-applies leaf labels without a disk
rebuild — the tree always shows icon + full name (not space-constrained like tabs). The shell's
`_refresh_tab_label(path)` repaints the tab in every managed group that has the file open (covers a
split showing it twice) plus the tree row.

**Tests.** `file_icon_store_test` / `tab_label_mode_store_test` (set/get/clear/rename/persist, isolated
temp config), `tab_label_formatter_test` (every mode × icon/no-icon, markers, initials cases),
plus extensions to `tab_strip_test` (`refresh_title` icon + ICON_SHORT) and `project_file_tree_test`
(icon prefix + `relabel`). Full suite green (653 passed); parse check clean; EXE rebuilt (108.5 MB).

**Follow-up — bigger icons + a richer picker.** The picker (`IconPickerDialog`) was reworked into a
larger, scrollable, **categorized** emoji grid (~149 curated single-glyph emoji across 8 labelled
sections) with big 46×46 buttons at font size 24, inside a `ScrollContainer` (clamped explicit window
size like `ColorPickerDialog`, `wrap_controls = false`), keeping the type/paste field (also enlarged).
`icon_picker_dialog_test` guards the `CATEGORIES` data (well-formed, >100 unique, no dups). For the tab
side: since the emoji is part of the title **text** (a `TabBar` can't size one text span apart from the
rest), the user chose to enlarge the whole tab label — `TabStrip` now applies a fixed
`add_theme_font_size_override(&"font_size", TAB_FONT_SIZE=20)` (vs the editor default 15), so emoji +
name both render larger; `tab_strip_test` asserts it. (Rejected: emoji-only-bigger via a rendered icon
texture in the tab's icon slot — it needs offscreen/async rasterization and would displace the
class-colour swatch; the simple font bump was the chosen, reliable path.)

---

## 2026-06-22 — Strenum rework: folder-based standalone files + dedicated tabs panel

**Why.** Strenums used to come in two shapes — a global `class_name` holder and inner-class
containers (`class_name Enums` → `class Quality:` → `Enums.Quality.Rare`). The container form forced
references through a holder and made detection content-based (regex for `const all: Array[StringName]`).
The user wanted strenums organized as **one file each under a `strenum/` folder at project root**,
called directly by name (`Quality.rare`), plus a dedicated hideable tabs panel for them.

**Storage model — folder-based, inner form removed.** A strenum is now simply a `class_name` file
whose path is under `<root>/strenum`. `ProjectClassIndex` records `_strenum_dir` in `build(root_dir)`
and flags `_strenum[declared]` when `is_strenum_path(path)`; the content check (`is_string_enum_holder`)
and all inner-class machinery were **deleted** across `ProjectClassIndex` (`_inner_strenum`,
`inner_strenum_names`, `is_inner_strenum`, `_clear_inner_strenum`), `DocumentScanner`
(`is_string_enum_holder`, `inner_classes`, `inner_strenum_classes`, `inner_class_body`,
`inner_class_members`, `inner_member_line`, the `_re_strenum_holder`/`_re_strenum_const`/`_indent_len`
that only served them), and `CompletionEngine` (`inner_strenum_names`, `_inner_strenum_members`,
`_locate_inner_member`, the dotted inner branch in `_collect_members`/`_locate_member`, `_leaf_of`).
Key simplification: a standalone `class_name Quality` with `const rare: StringName` resolves
`Quality.rare` through the **generic class-member path** already — so strenum-ness now only drives
syntax colour (`strenum_highlight_names`), the return-type picker (`ReturnTypeCatalog` lost its
`inner_strenums` param), argument binding/lint (`_strenum_by_leaf` maps a param leaf → strenum
`class_name`), and the panel. `StringEnumExpander` is single-form now (`_expand_inner` gone) and gained
`enum_name_of` / `file_name_for`.

**Sugar creates a file.** `CodeEditorView._try_expand_strenum` no longer expands inline — on Enter it
removes the `strenum Name: a, b` line and emits `strenum_file_requested(decl_line)`. The shell
(`_on_strenum_file_requested`) writes `strenum/<name>.gd` (via `_write_file`), indexes + re-highlights
it, and reveals it in the panel. The "Convert to string enum" context action (`_convert_enum`) routes
through the same path (removes the `enum {}` block, creates the file).

**The strenum panel** (`ui/strenum_panel.gd`, `StrenumPanel extends PanelContainer`). A hideable bottom
dock (`Ctrl+Shift+E`, rebindable; default `KEY_E|CTRL|SHIFT`) with a header (collapse-to-header + ✕). It
hosts **one dedicated `EditorGroup`** built by the shell and run through a strenum-specific wiring
(`_register_strenum_group` + `_on_strenum_opened`/`_on_strenum_active`/`_on_strenum_closed`) that reuses
`_create_view` (full editing/completion/diagnostics) but with no close button, no split, no tab context
menu. The group lives **outside** the split tree, so the shell's lookups were made strenum-aware:
`_group_of` (tree ∪ strenum group) backs `_doc_anywhere`/`_view_anywhere`/`_focus_path`/`_persist`, and
`_managed_groups` (tree + strenum group) backs `_all_views`/`_autosave_modified`. `_set_active_group`
and `_on_view_focus_entered` ignore the strenum group so focusing a strenum editor never retargets
opens/saves. Tabs are **reorderable** via a new opt-in `TabStrip.set_reorderable(true)`: an in-strip
drag carries `DRAG_REORDER_KEY` (the source index) and `_drop_data` calls `apply_reorder(from, to)`,
which moves the tab + its `_paths` entry and emits `tabs_reordered` — done ourselves (no native TabBar
rearrange) so it works headless. (Aside: GDScript can't `super._get_drag_data()` on an engine virtual —
that's why we don't defer to native rearrange.) Order + open-state persist via Settings
(`STRENUM_TAB_ORDER` / `STRENUM_PANEL_OPEN`); `_ordered_strenum_paths` replays the saved order.

**Go-to-def.** `_go_to_definition_at` routes a definition whose path is a strenum file to
`_reveal_strenum` (panel) instead of the main editor.

**Tests.** Updated `project_class_index`/`completion_engine`/`document_scanner`/`strenum_arg_lint`/
`return_type_catalog`/`diagnostics_controller`/`string_enum_expander`/`scroll_anchor` to folder-based,
flat `Name.member` strenums (all inner-class cases dropped); added `strenum_panel_test` (open/collapse,
reorder-keeps-`_paths`-synced) and `strenum_sugar_test` (Enter emits the request + removes the line).
Full suite green (620), parse-clean, EXE built.

## 2026-06-22 — Move line / selection up & down (Alt+Up / Alt+Down)

Added the common IDE gesture: move the focused line — or the whole selected block — one row up/down,
swapping with the adjacent line, selection following.

- **Pure logic** in `features/line_mover.gd` (`LineMover`): `move(lines, from, to, direction)` →
  `{lines, from, to}` (the full new arrangement + the block's new range) or `{}` at a buffer boundary /
  invalid range. `UP`/`DOWN` = -1/+1. Fully unit-tested (`tests/unit/line_mover_test.gd`, 8 cases incl.
  boundaries, multi-line block order, round-trip).
- **View** `CodeEditorView.move_lines(direction)`: derives the target block from the selection via the
  existing `CommentToggle.selection_range` (caret line, or selection with the trailing col-0 line
  excluded), refuses a move whose swap window overlaps a read-only trait mirror, then re-sets only the
  changed window with `set_line` (no scroll jump) and shifts the caret/selection by `direction`. Reported
  as an edit (tab/auto-save/lint react).
- **Rebindable shortcuts** `MOVE_LINE_UP` / `MOVE_LINE_DOWN` (defaults Alt+Up / Alt+Down), dispatched in
  `editor_shell._dispatch_shortcut` → `_move_lines_active`. Sits alongside the existing Alt+Left/Right
  navigate actions (no conflict). Docs-overlay entry added under `EDITOR`.
- Verified: parse check clean, full suite 614/614, EXE rebuilt.

---

## 2026-06-22 — Duplicate-member diagnostic (same-class name collision → error)

Added an in-process lint that flags two members declared with the **same name in the same class
scope** — the headline case being a `var foo` and a `func foo()` on one class — which the GDScript
compiler rejects as a duplicate declaration. Surfaced as an ERROR on the *later* declaration, naming
the kind and line of the first (`"Member 'foo' is already declared in this class (as a variable on
line 1)."`).

- **`features/member_collision.gd`** (`MemberCollision`, pure, no state). Indent-based scope walk:
  a stack of `_Scope` (inner helper class) where the root is the file's main class (column-0 members)
  and every inner `class X:` body pushes its own scope. Only *direct* members count — a line is a
  member only when its indent equals its class's body indent, so a `var` that is really a local inside
  a `func` body (deeper indent) never collides with a real member (no false positives on function
  locals). `_settle()` pops scopes on dedent and resolves a freshly-opened class's body indent from
  its first member line. Lines are masked via `GdCodeMask.code_only` so a name in a comment/string
  never trips.
- **`DocumentScanner.member_decl_at_line(line) -> {kind, name}`** — new sibling to `member_at_line`,
  reusing the existing module-level decl regexes (`_re_inner_class`/`_re_func`/`_re_var`/`_re_const`/
  `_re_enum`/`_re_signal`); also recognises an inner `class` header and reports the declaration *kind*.
  `member_at_line` is untouched (trait collision keeps its prior behaviour).
- **Wiring** mirrors the shadow-lint source exactly: a `_duplicate` source dict in
  `DiagnosticsController` (run in `_run_pending_lint` + `lint_now`, gated by `_duplicate_enabled()`),
  `clear_duplicate()`, merge/totals/clear-file inclusion; a live toggle in `editor_shell._on_setting`;
  Settings key `editor/duplicate_members` (default on) + a "Duplicate class members (error)" toggle in
  the Settings panel's Diagnostics section.
- **Tests:** `tests/unit/member_collision_test.gd` (8 cases: var/func collision, later-only flagging,
  distinct-names clean, signal/enum collision, func-body local not a member, inner-class own scope,
  inner-class name vs outer member, comment/string ignored). Full suite 606 green; EXE rebuilt.

---

## 2026-06-22 — Features-panel coverage audit + Ctrl+Space made rebindable

Audited the IDE Features panel (`DocsCatalog`, Alt+Home) and the shortcut registry against the
shipped feature set; closed two kinds of gaps.

- **Docs catalog backfill (16 entries).** Shipped features that had no sample in the overlay:
  enum-keyed Dictionary entry, string-enum arguments, signature help, inlay type hints (AUTOCOMPLETE);
  Ctrl-click go-to-def, hover type card (locals), navigate back/forward (NAVIGATION); shadowed engine
  names (DIAGNOSTICS); return-type picker, enum⇄strenum convert (TYPING); reopen closed tab, toggle
  comment, split editor groups, file explorer, doc-comment preview, syntax colours (EDITOR). Guarded by
  `docs_catalog_test.test_previously_missing_features_are_documented`.
- **Force-completion is now a rebindable shortcut.** `ShortcutActions.TRIGGER_COMPLETION` existed as a
  dead constant — Ctrl+Space was hardcoded in `CodeEditorView._gui_input`. Added it to
  `ShortcutDefaults` (binding `Ctrl+Space`, ordered after Open Folder, label "Trigger Completion") so it
  shows in the settings shortcut list. The trigger stays **view-local** (the popup-prefix trick needs
  `_gui_input`, which runs before the shell's `_shortcut_input`): the view exposes
  `set_completion_trigger_check(cb)` and the shell injects `_is_completion_trigger` (a registry match),
  mirroring the existing provider-injection pattern. With no provider (view-only tests) it falls back to
  the hardcoded Ctrl+Space. Covered by `shortcut_defaults_test` (binding/label + an every-action
  has-binding-and-label invariant).

Pipeline: parse-clean · 598 tests pass · EXE rebuilt.

---

## 2026-06-22 — completion/sugar batch: override-method, postfix, await-signal, typed `ret`

Four enhancements found by evaluating the existing sugar/recommendation surface (a fifth — call-site
parameter-name inlay hints — was **rejected**, see below). Each shipped independently (parse → tests →
build → commit), pure-logic-first.

**P4a — typed `ret`** (`features/new_line_sugar.gd`). `NewLineSugar.ret_with_default(text_above,
indent_width)`: when the `ret` new-line-sugar expands inside a `func … -> T:` whose `T` is non-void,
it seeds `return <default>` (default via `ReturnDefaults.value_for`) instead of a bare `return `. A
`_re_func_header` climbs the lines above the `ret` line to the nearest header shallower than the
`ret` indent (skipping `if`/`for` blocks); an untyped/`void` enclosing func falls back to bare. Wired
in `CodeEditorView._expand_new_line_sugar` (builds the text-above from the buffer, only for the `ret`
prefix). Gated by the existing `editor/newline_sugar`.

**P4b — `await ` signal completion** (`intel/completion_engine.gd`). A new arm in `complete()`:
`_re_await_operand` detects the caret sitting in an `await <operand>`. `await receiver.` constrains
the member popup to signals (`_only_signals`, falling back to the full member list if the type has
none, so the popup never blanks); a bare `await ` ranks this script's own + inherited signals plus
`get_tree().create_timer(0.0).timeout` (`_await_signal_items`) ahead of the usual globals (so
`await some_coroutine()` stays reachable).

**P1 — override / virtual-method completion.** At a class-body **declaration context** (`_re_decl_context`
= the partial is the line's only token), completion offers the overridable engine virtuals of the
script's native ancestor as full typed stubs. `ClassDbIndex.virtual_methods_of(class)` returns
`METHOD_FLAG_VIRTUAL` methods (`_ready`, `_process(delta: float)`, …) with arg/return info — disjoint
from `members_of` (which skips `_`-prefixed names), so no duplicate. `OverrideMethodSource.specs(virtuals,
defined)` (pure, `features/`) builds `{name, insert_text}` stubs (`func … -> T:` + `pass` / `return
<default>`), skipping already-defined funcs. `CompletionEngine._override_items` emits them with
`detail = DETAIL_OVERRIDE` and the full multi-line `insert_text`; `CodeEditorView._try_commit_override`
commits a **re-indented** multi-line insert on Enter/Tab (CodeEdit's plain word-replace would
under-indent the body in nested classes). Gated by `offer_override_completions` ← `editor/override_completion`.

**P2 — postfix completion.** Typing `<expr>.<id>` and picking the option rewrites the statement
(`velocity.length().if` → `if velocity.length():`; ids if/for/while/var/not/return/match/print/notnull).
`PostfixTemplate` (pure, `features/`): `expand(receiver, id) → {text, caret}`, `trailing_receiver` to
recover the receiver at commit, table-driven like `NewLineSugar`. Offered only for a **statement-start
chain** (`_re_postfix_context` — the whole line after indent is a clean chain ending in `.partial`),
so `x = velocity.if` is never offered/rewritten. `CompletionEngine._postfix_items` emits options with
`detail = DETAIL_POSTFIX` and `insert_text = SENTINEL + id`; `CodeEditorView._try_commit_postfix`
detects the sentinel, recovers the receiver from the line, and rewrites (consuming the event without
ever inserting the sentinel). Gated by `offer_postfix_completions` ← `editor/postfix_completion`.

- **GOTCHA (CodeEdit completion filtering, hard-won).** CodeEdit filters popup options by a
  **subsequence match on the DISPLAY text**, and **hides an option whose display exactly equals the
  fully-typed word** (nothing left to complete). So a postfix option displayed as plain `if` *vanished*
  the instant the user finished typing `expr.if` (and the controller re-requested at that column) —
  confirmed by probing the controller path at cols 9/10/11 (`n = 9 / 3 / 0`). Fix: the mapper appends a
  letter-free `DISPLAY_SUFFIX` (`" →"`) to postfix displays, so the display is never exactly the typed
  id and the marker can't broaden the subsequence filter (col 11 → `n = 1 [if →]`). `insert_text` does
  **not** affect filtering. The e2e (`completion_e2e_test`) drives the realistic fully-typed `velocity.if`
  state through the live popup + the view commit.

**Rejected — call-site parameter-name inlay hints (P3).** The idea: greyed `paramName:` before each
argument in a call. **Not buildable** with this IDE's architecture: true positional inlay hints need the
editor to *reserve horizontal space* so text reflows around the hint; Godot's `CodeEdit` has no inlay
API and the overlays here are strictly draw-only (`MOUSE_FILTER_IGNORE`), so a mid-line hint would paint
*over* the argument digits (unreadable). End-of-line is the only non-overlapping draw spot (see the
existing `inlay_hint_renderer`), which loses the positional value. Signature help already shows param
names (active one highlighted) while the caret is inside the call, so this was dropped rather than
shipping an overlapping or end-of-line-summary variant. Don't rebuild without a new rendering mechanism.

**Verified:** unit (`new_line_sugar`, `override_method_source`, `postfix_template`, `class_db_index`),
engine + e2e (`completion_engine`, `completion_e2e`), full suite 593 pass; headless parse clean; EXE built.

## 2026-06-21 — intelligent enum-keyed Dictionary entry (scaffold + value separator + fill-all)

Made `Dictionary[Enum, V]` literals type-aware: when the key type is an enum-like type the user
created (native `enum`, global strenum holder, or inner-class strenum), the editor scaffolds keys and
seeds the value slot, plus a right-click "Fill all enum keys" bulk action. Driven by the prompt's
example `var resistances: Dictionary[GE.DMG, float] = {`.

- **Pure helper `features/dict_key_fill.gd` (`DictKeyFill`).** `parse_types(line)` extracts `{key_type,
  value_type}` from a `Dictionary[K, V]` decl (top-level-comma split tolerates a nested `Array[int]`
  value). `is_inside_literal(line, col)` = caret sits right inside the decl's own empty `{}` (assignment
  `=` before the `{`, only whitespace between `{` and caret — so a caret past `}` doesn't match).
  `key_prefix(type)` → `GE.DMG.` (bails on a lowercase/builtin type). `entry_line`/`fill_block` build
  `KEY : <zero>,` lines, the value defaulted via `ReturnDefaults.value_for` (float→0.0, int→0, …). Fully
  unit-tested (`tests/unit/dict_key_fill_test.gd`).
- **Engine member enumeration `CompletionEngine.enum_key_names(text, key_type)`.** Returns the
  fully-qualified member names (`GE.DMG.FIRE`, `Direction.north`) of an enum-like key type via the
  existing `_all_members`. A **dotted** type (`GE.DMG`, `Enums.Quality`) resolves to only its own
  enum/strenum members (no base leak) → accept any int-enum CONSTANT or StringName const; a **bare**
  holder (`Direction`) walks the `extends` chain too, so it's restricted to StringName consts — that
  excludes inherited Object/RefCounted int constants (`CONNECT_*`, `NOTIFICATION_*`) which aren't keys.
- **Editor scaffold (`CodeEditorView._try_dict_key_scaffold`, on the Enter chain in `_gui_input`).**
  Enter inside an enum-keyed literal drops to a fresh body line, pre-inserts the key prefix (`GE.DMG.`),
  and pops member completion (`request_code_completion(true)`; the popup is the normal member-access path
  — verified by `test_completion_at_scaffolded_dict_key_prefix_lists_members`). Two cases: first entry
  (caret in the empty `{}` — splices the prefix line before the `}`) and continuation (Enter at the end
  of a completed `KEY : VALUE` line — ensures a trailing comma, then adds the next prefix line).
- **Value separator (`_try_dict_value_separator`, a `_apply_typing_fixes` structural fix).** When a
  dict-literal body line becomes a complete, valid fully-qualified enum key (matches `enum_key_names`
  for the enclosing decl), auto-appends ` : ` and stops (no completion re-request — the value, e.g. a
  float, has none). Fires whether the key was completed from the popup or typed by hand.
- **Right-click "Fill all enum keys" (`EditorShell._append_dict_fill_action` / `_fill_dict_enum_keys`).**
  Shown when the clicked line is (or sits inside, via `_dict_decl_line_for`) an enum-keyed dict literal.
  Replaces the literal body with one `KEY : <zero>,` entry per enum member, spliced between `{` and `}`
  by `CodeEditorView.replace_dict_literal` (a `ScrollAnchor`-preserving multi-line replace).
- **Wiring.** The view holds no engine reference — a new `set_enum_key_provider` callback
  (`_engine.enum_key_names`) mirrors the existing hover/link/type-hint provider pattern. The two
  view-side scaffolds are decoupled; the bulk fill lives in the shell (the only coordinator).
- Verified: parse-clean, full suite 566 green (0 SCRIPT ERROR), release EXE rebuilt (108.5 MB).

## 2026-06-21 — hover/navigation IDE batch (the four follow-ups to the type card)

Built the follow-ups flagged by the type-card entry below, all reusing the engine's existing type
resolution. Each shipped as its own green commit.

- **Member-type hover for project types.** `CompletionEngine.member_symbol_at` resolves `receiver.member`
  to a project member descriptor `{name, kind, type, value, owner}` by walking the receiver's project
  extends chain (`_project_member`) and stopping at the engine base — so a user member shows its real
  type/owner instead of `native_symbol_at`'s pre-existing "point at the native base" fallback. `self.`
  checks the current file's own members first. The shell's hover provider tries it **before**
  `native_symbol_at` (engine members still get their rich doc card). `LocalSymbolCard` gained an optional
  `Owner.` prefix.
- **Doc comments in the hover card.** `_doc_comment_above(lines, decl_line)` gathers the contiguous `##`
  block above a var/const/member declaration; `LocalSymbolCard` renders it as prose via `DocMarkup.to_rtl`
  (same path engine cards use), capped to stay a teaser.
- **Inlay type hints.** `ui/inlay_hint_renderer.gd` (`InlayHintRenderer`, sibling to `DocCommentRenderer`)
  paints a faint `: Type` after each visible inferred `var x := expr` whose type resolves. Decoupled like
  the hover provider: the view forwards an engine-bound provider (`CompletionEngine.inferred_decl_type`,
  the read-only twin of `rewrite_untyped_declaration`); per-visible-line in `_draw`, no whole-file
  recompute. Gated by `editor/inlay_type_hints` (default on). Coexists with auto-type-by-value (which
  rewrites the line on line-left → then it's explicit → no hint).
- **Ctrl-hover go-to-definition.** Holding Ctrl + moving over a linkable identifier underlines it
  (`ui/ctrl_link_overlay.gd`, `CtrlLinkOverlay`) and shows a pointing-hand cursor; Ctrl-click jumps.
  `CodeEditorView` tracks the mouse/Ctrl in `_gui_input` (motion + ctrl-click + ctrl-release), computes
  the word span (static `word_span`, unit-tested), and re-queries the engine only when crossing to a new
  identifier (span cache). Linkability (`_link_target_at`) and the jump (`go_to_definition_requested` →
  shared `_go_to_definition_at`, also used by F12) are decoupled provider/signal pairs the shell binds.
- **Signature help.** `CompletionEngine.signature_at` parses the enclosing call (forward scan skipping
  string/`#` regions to count the active arg), resolves the function (current file → self-base chain →
  project receiver), and returns `{name, params, return_type, active}`. `ui/signature_help.gd`
  (`SignatureHelp`, a `top_level`, mouse-ignore `PanelContainer`) floats above the caret with the active
  param highlighted (`features/signature_label.gd`, `SignatureLabel`). The shell updates it on
  caret-moved/edited and hides it on tab/group switch (`_set_active_group`). Gated by
  `editor/signature_help`. **Engine-method signatures aren't covered** (only GDScript source functions) —
  the open follow-up.

GOTCHA recorded: `CodeEdit.get_rect_at_line_column` returns a **Rect2i**, so `Transform2D * rect.position`
is a parse error (`Transform2D * Vector2i`) — wrap in `Vector2(...)`. Caught by the post-edit stderr scan
(the shell parse-failed while the engine/pure tests still passed green).

## 2026-06-21 — hover a local var/const/parameter → type card

User request: hovering a variable or constant should show its type, like Rider/VSCode. The hover
panel already existed (`CodeEditorView._get_tooltip` → `_hover_provider` → `EditorShell._hover_card_bbcode`)
but only resolved **engine** symbols (`CompletionEngine.native_symbol_at` + `SymbolCard`); a local
declaration showed nothing. Added the local-symbol fallback, reusing the engine's existing type
resolution.

- **`CompletionEngine.local_symbol_at(text, line, column)` (new).** Returns a value-symbol descriptor
  `{name, kind, type, value}` (`kind` ∈ `variable`/`constant`/`parameter`) for the **bare** identifier
  under the mouse, or `{}` for none / a member chain (`before.ends_with(".")` → native owns it) / a
  non-value symbol. Helpers: `_param_symbol` (finds the enclosing func via `_re_func_decl` scanning
  upward + `_enclosing_func_name`, then `DocumentScanner.func_params`; **typed params only** — an
  untyped param has no type to show), and `_decl_symbol` (per-name `var|const` regexes built inline
  like `DocumentScanner.var_type`: explicit `: Type` → that; else infer the `=`/`:=` RHS via the
  existing `infer_type`; const carries its RHS as `value`). Param is checked first (most-local binding).
- **`features/local_symbol_card.gd` (new, `LocalSymbolCard`).** Pure/static BBCode formatter — sibling
  to `SymbolCard` (engine docs) per the SRP rule, not a method bolted onto it. Renders
  `name : Type = value` + a dim kind label, palette via `ThemeProvider` (const name → `CONSTANT`, else
  `MEMBER`; type → `TYPE`). Omits the `: Type` when type is "" (untyped/uninferrable); inlines a
  const's value (trimmed to 80 chars).
- **`EditorShell._hover_card_bbcode`.** Restructured: try `native_symbol_at` first (unchanged engine
  card path), and on `{}` fall back to `local_symbol_at` → `LocalSymbolCard.render`. Ordering matters —
  for a local, `native_symbol_at` already returns `{}` (its `_decl_line` finds the `var`/`const` and
  skips the inherited-member branch), so the fallback fires cleanly. (Known overlap: a param/var that
  shadows a native member name like `name` still shows the engine card — `native_symbol_at` is
  scope-unaware and wins; rare, left as-is.)
- **Tests:** `tests/unit/local_symbol_resolve_test.gd` (11: typed/inferred/const-value/param/untyped/
  member-access-deferred/bare-type/unknown/no-ident) + `tests/unit/local_symbol_card_test.gd` (4:
  name+type+kind, const value inline, untyped omits `:`, empty name → ""). Full suite 520 green; EXE rebuilt.

Follow-up candidates (suggested to the user, not built): member-access type hover for *project* types
(currently `native_symbol_at` claims those and points at the native base), inlay/end-of-line type hints
for inferred `:=` decls, Ctrl-hover go-to-definition underline, and parameter/signature help in calls.

---

## 2026-06-21 — customizable folder colour on the project file tree (right-click)

User request: right-click a folder row in the left FileSystem panel and change its font colour.

- **`core/folder_color_store.gd` (new, `FolderColorStore`).** Mirrors `SyntaxColorStore`'s shape:
  persists an absolute-path -> hex-colour `Dictionary[String, String]` as one JSON string in
  Settings (`SECTION_FILE_TREE` / new `FOLDER_COLORS` key — unlike `HiddenPathsStore`'s
  `PackedStringArray`, a folder colour needs a value per path, not just membership), plus the same
  transient (non-persisted) `set_preview`/`clear_preview` layer so a colour-picker drag can show live
  without committing to disk. `has_color`/`color_of`/`set_color`/`clear` round out the API.
- **`ui/project_file_tree.gd`.** New `_dir_color(dir_path, depth_color, is_hidden)` (parallel to the
  existing `_leaf_color`): returns the stored override when `FolderColorStore.has_color(dir_path)`,
  else the depth "rainbow" colour; dims to alpha 0.4 when hidden, same as files. Wired into both
  `_populate` (disk rebuild) and `_recolor_children` (in-place repaint via `recolor()`).
- **`ui/file_context_menu.gd`.** `show_for` gained a `has_color` param; a folder row's menu now also
  shows "Set Folder Colour…" (always) and "Reset Folder Colour" (only when an override exists). New
  `Action.SET_FOLDER_COLOR` / `Action.RESET_FOLDER_COLOR`.
- **`main/editor_shell.gd`.** A second `ColorPickerDialog` instance (`_folder_color_dialog`) — kept
  separate from the existing syntax-colour `_color_dialog` rather than overloading its
  `_pending_color_id` (a `SyntaxColorStore`-specific `StringName` target id) with a path-keyed
  concern; SRP per `CLAUDE.md`. `_open_folder_color_dialog(path)` / `_on_folder_color_preview`/
  `_picked`/`_cancelled` parallel the syntax-colour handlers 1:1 (preview stages into the store's
  transient layer + `_file_tree.recolor()`; Apply persists; Cancel rolls back).
- Tests: `tests/unit/folder_color_store_test.gd` (persisted + preview-layer behaviour, isolated
  Settings config) and two new cases in `project_file_tree_test.gd`
  (`test_folder_with_color_override_uses_it`, `test_recolor_reflects_new_folder_color` — both use
  `Color(0.2, 0.6, 1.0)`, which round-trips exactly through the hex-string store; half-integer-at-255
  values like `0.9`/`0.5` don't and produced a flaky-looking off-by-a-rounding-step failure during
  development). Full suite (502 cases) green; parse clean; EXE rebuilt.

**Follow-up fix (same day):** the picker opened pre-seeded with `ThemeProvider.TYPE` for a folder
with no override — not what that folder actually shows (the depth "rainbow" colour, which varies by
nesting level). New `ProjectFileTree.current_color_of(dir_path)` looks up the folder's live
`TreeItem` and returns its actual `get_custom_color(0)` (override or rainbow fallback alike), so the
dialog now always opens on what the user sees, not a guess. `_open_folder_color_dialog` in the shell
now seeds from this instead of branching on `FolderColorStore.has_color`. 3 new test cases
(`test_current_color_of_matches_rendered_row_with_no_override`,
`test_current_color_of_reports_override`, `test_current_color_of_unknown_path_is_white`). Full suite
(505 cases) green; parse clean; EXE rebuilt.

## 2026-06-21 — drag-and-drop reorder/grouping for the return-type list editor

Follow-up to the customizable return-type picker (below): "refine the UI, enable drag and drop to
reorg position and allow drop multiple types into a group, besides showing the types of each group."

- **`ui/return_type_tree.gd` (new, `ReturnTypeTree extends Tree`).** Godot's `Tree` has no drop
  signals, so this overrides the `Control` drag virtuals directly. Both virtuals are split into a
  thin engine-facing wrapper plus a pure, directly-testable method: `_get_drag_data` /
  `_collect_drag_paths` (gathers every multi-selected row's metadata path, falling back to the row
  under the cursor if nothing is selected), and `_can_drop_data`/`_drop_data` / `_can_drop_at`/
  `_drop_at`. Two independent reasons forced the split, both hit while writing the headless test:
  `get_item_at_position`/`get_drop_section_at_position` are position-derived and unreliable headless
  (the existing `CLAUDE.md` drag-and-drop gotcha, now extended to `Tree`); and `set_drag_preview()`
  — called from `_get_drag_data` to show `"N types"` while dragging — asserts
  `gui_is_dragging()` and throws an engine `ERROR:` to stderr if invoked outside a real,
  engine-initiated drag (the test runner can't catch it — it's not a GDScript error — so it only
  surfaces by scanning stderr, exactly the discipline `CLAUDE.md` already calls for). Tests therefore
  drive `_collect_drag_paths`/`_can_drop_at`/`_drop_at` directly and never touch `_get_drag_data`'s
  preview path. A single `rows_dropped(from_paths, to_path, section)` signal carries the drop result
  up to the dialog.
- **Model — `ReturnTypeLayout.move_leaves`/`move_group` (pure, new).** Drag targets are resolved
  **by value, not by index**: tokens are unique across the whole layout (an existing invariant — see
  `add_type`/`available_types`), so after removing the dragged leaves from a working copy, the drop
  target is re-located by its token/group-name rather than shifting stale indices through the
  removal (sidesteps the index-arithmetic bugs that approach invites with multiple simultaneous
  removals). `move_leaves(layout, from_paths, to_path, section)`: drop **on** a group appends to it;
  drop **on** a bare leaf wraps both into a brand-new group (drag type A onto type B → a group
  containing `[B, A]`); drop **on** a leaf already nested in a group joins that group; above/below
  (`section` -1/1) reorders in place at whichever level the target lives. Multiple simultaneously
  selected leaves move together, in selection order. Entries that resolve to a *group* in
  `from_paths` are silently ignored by `move_leaves` (groups don't merge into other groups — no
  nesting). `move_group(layout, from_i, to_path, section)` is separate and simpler: since exactly one
  removal happens at a known index, the destination index just shifts by one (no value-lookup
  needed); a `to_path` reaching into a group, or pointing at the dragged group itself, is a no-op.
- **Dialog wiring (`ui/return_type_list_dialog.gd`).** `_tree` is now a `ReturnTypeTree` with
  `select_mode = SELECT_MULTI` and `drop_mode_flags = DROP_MODE_ON_ITEM | DROP_MODE_INBETWEEN`;
  `_on_rows_dropped` picks `move_group` when the sole dragged row is a group, else `move_leaves`.
  Each group row's `_rebuild` pass now also sets a tooltip listing its contained types' display
  labels (`"(empty — drag a type here)"` when empty) — visible without expanding the row, on top of
  the children that are already shown expanded. Hint label updated to mention dragging.

**Tests:** extended `tests/unit/return_type_layout_test.gd` with `move_leaves`/`move_group` cases
(top-level reorder above/below, drop-onto-group, drop-onto-leaf merge, multi-select-into-group,
drop-onto-nested-leaf, in-group reorder, group-source ignored, group reposition, no-op when the
target is inside a group or is the dragged group itself). New
`tests/unit/return_type_tree_test.gd` (`node_test_case`) drives `_collect_drag_paths` and
`_can_drop_at`/`_drop_at` directly (hand-built `TreeItem`s + `TreeItem.select()`) — never
`_get_drag_data`/`_drop_data` themselves, for the two headless caveats above. Full suite 492/492
green; parse clean; EXE rebuilt.

## 2026-06-21 — fix: return-type list editor toolbar/footer pushed off-screen

**Symptom (user, via screenshot):** the "Customize return-type list" dialog showed only the
scrollable type list — no toolbar buttons above it, no Reset/Close row below.

**Root cause:** `ReturnTypeListDialog` (`ui/return_type_list_dialog.gd`) had `wrap_controls = true`.
A `Window` with that set sizes itself to its content's *combined minimum size* — the `Tree` plus the
flow-laid toolbar made that minimum taller than the screen, and centering then pushed the toolbar
(top) and footer (bottom) outside the visible area, leaving only the `Tree`'s middle section on
screen. This is the same `wrap_controls` trap already documented in `CLAUDE.md` from the
`ColorPickerDialog` incident — recognized purely from the screenshot's symptom shape (only the middle
content visible) without needing to run the app.

**Fix:** `wrap_controls = false` + an explicit size in `open()` clamped to
`get_tree().root.size` (`popup_centered(Vector2i(mini(460, w-60), mini(580, h-60)))`); the `Tree`'s
own internal scrolling absorbs a long list instead of growing the window.

**Tested:** new `tests/unit/return_type_list_dialog_test.gd` (`node_test_case`) mounts the dialog and
asserts `wrap_controls` is false and that it actually built a `Tree` plus more than 4 `Button`s — a
regression guard against the same trap recurring silently. Full suite 476/476 green; EXE rebuilt.

---

## 2026-06-21 — keep the first visible line fixed when sugar adds lines (`ScrollAnchor`)

**Symptom (user):** "on some occasions our sugar autocompletes move the panel's first and last lines —
the edited line jumps to the last visible line and the scrollbar moves. I'd prefer the first visible
line not to change; only the last one should move as lines are added."

The line-adding sugar transforms in `ui/code_editor_view.gd` (`_try_expand_strenum`,
`insert_trait_block`, `_try_expand_var_value`, `_try_add_return_type`) each do
`remove_text` → `set_caret_*` → `insert_text_at_caret(<multi-line>)`. That multi-step mutation lets
CodeEdit's own viewport adjust drift the top visible line (an intermediate `set_caret`/insert can
re-scroll), so the edited region can end up dragged toward the bottom.

**Fix — `features/scroll_anchor.gd` (`class_name ScrollAnchor`, SRP: scroll preservation only).**
Constructed *before* the mutation, it captures the pre-edit visible range
(`get_first_visible_line()` / `get_last_full_visible_line()`). `restore()` (called right after the
suppressed mutation block) re-pins the top with `set_line_as_first_visible(_first)`, then — only if
the post-edit caret fell past the captured bottom — nudges down the minimum with
`set_line_as_last_visible(caret)` so the caret never hides. It decides purely from the *pre-edit*
range + the post-edit caret line, never from scroll values read back after the edit (those update
deferred and race a synchronous restore — confirmed in a headless probe: setting `scroll_vertical`
and immediately reading `get_first_visible_line()` doesn't reflect the new value yet; and
`set_line_as_last_visible` makes the target line *partially* visible, scrolling a sub-line amount,
which `get_last_full_visible_line()` still excludes — hence index-based capture, not float reads).

Net: editing inside the viewport keeps the top exactly fixed (scroll unchanged); editing on the
bottom edge nudges the minimum (sub-line) to keep the caret visible — exactly "first line fixed, last
line moves on lines added".

**Follow-up — the right-click return-type picker.** A second path also jumped: `_apply_return_type`
(`main/editor_shell.gd`) applies the picked `-> Type` + seeded `return` via
`view.set_document_text(...)`, which replaces the *whole buffer* — scroll resets to 0, then re-adjusts
to the caret line, dragging the edited func to the viewport bottom. The four Enter transforms above
don't cover it (it's not a localized insert). Wrapped that call in a `ScrollAnchor` too (captured
before `set_document_text`, restored after). Covered by
`test_restore_holds_top_across_whole_buffer_replace` (a genuine regression: without restore, the
caret line lands at the bottom). NOTE: other `set_document_text` callers (find/replace, rename) are
left as-is for now — only the picker was reported.

**Tested** (`tests/unit/scroll_anchor_test.gd`, needs a real sized viewport — sets `tree.root.size`
+ the view's size and pumps frames): unit tests drive `ScrollAnchor` directly (scroll the view away,
assert `restore()` re-pins / nudges), plus integration tests through the real var-value / return-type
/ strenum Enter transforms assert the first visible line holds. Full suite green (461), parse clean,
EXE rebuilt.

## 2026-06-21 — customizable return-type picker (user order + groups)

The picker list is now **user-customizable in Settings**: reorder entries and gather types into named
**groups** that render as hover-expand submenus. Default behaviour is unchanged (a flat layout
identical to the old order).

- **Model — `features/return_type_layout.gd` (`ReturnTypeLayout`, pure).** A *layout* is an ordered
  `Array` of leaf tokens (`String`: a static type, or a category placeholder `@enums`/`@classes`/
  `@strenums`) and one-level groups (`{group, items}`). `default_layout()` = `void` + builtins−Variant
  + the three placeholders (expands to exactly the old flat order). JSON (de)serialise with a
  default fallback (instance `JSON.parse()` to avoid logging on bad input). Path-based edit ops
  (`[i]` top-level / `[gi, ii]` in-group), all pure: `move`, `remove` (a removed group un-nests its
  items so types aren't lost), `add_type`, `new_group`, `move_into_group`, `move_out`, `rename_group`,
  `available_types`.
- **Persistence — `features/return_type_layout_store.gd` (`ReturnTypeLayoutStore`).** JSON string in
  Settings (`SECTION_EDITOR`/`RETURN_TYPE_LAYOUT`), paralleling `SyntaxColorStore`: `current()` /
  `save()` / `reset()`.
- **Catalog — `ReturnTypeCatalog.build(layout, …)`** now returns a *tree*: top-level leaf options
  `{label,type,default,kind}` and groups `{group, items:[options]}`. A shared `_expand` fans a
  placeholder out to its live options; whole-tree de-dup; empty groups/placeholders dropped. The old
  `options(...)` stays as a thin wrapper over `build(default_layout(), …)`, so prior call sites/tests
  are unchanged.
- **Picker — `ReturnTypeMenu.show_tree(entries)`** renders leaves as coloured-swatch items and groups
  as child `PopupMenu` submenus (`add_submenu_item`); all items index one `_actions` array, every
  submenu's `id_pressed` routes to the same dispatch; submenu nodes get unique sequential names and
  are freed on each show. The shell's `_show_return_type_menu` loads the layout, builds the tree, and
  maps it to a render-tree (`_return_type_leaf`).
- **Editor — `ui/return_type_list_dialog.gd` (`ReturnTypeListDialog`, `PopupWindow`).** A `Tree`
  mirrors the layout (group rows inline-editable for rename; each leaf shows its syntax-colour swatch);
  a button toolbar (Up/Down, New group, **Move into group ▾** + **Add type ▾** `MenuButton`s, Move out,
  Remove, Reset to default, Close) runs a `ReturnTypeLayout` op → `ReturnTypeLayoutStore.save` →
  rebuild. Self-contained (static tokens/placeholders only; no live engine). Opened from a new
  **"Customize…"** button in the settings panel (`customize_return_types_requested` signal → shell owns
  the dialog).

Tests: `return_type_layout_test` (model + every op), `return_type_layout_store_test`
(`settings_test_case`), extended `return_type_catalog_test` (`build` tree / groups / placeholder
expansion / empty-drop). The dialog + submenu wiring are UI/integration paths. Full suite 475/475
green; EXE rebuilt.

---

## 2026-06-21 — force explicit function return types + right-click return-type picker

Every function should declare a concrete return type (the strict-typing rule). Two mechanisms,
gated by **`editor/force_return_type`** (default on):

**1. Default to `-> void`.**
- The `f` new-line sugar now expands to `func () -> void:` (caret still before `(` to type the name);
  see `features/new_line_sugar.gd`, covered by `new_line_sugar_test`.
- A hand-typed header gets it on Enter: `_try_add_return_type` in `ui/code_editor_view.gd` (added to
  the Enter chain beside `_try_expand_var_value`). When the caret is at the end of a `func ...():`
  header with no `->`, it rewrites the line via `ReturnTypeSugar.with_void` and drops to an indented
  body line. `ReturnTypeSugar.needs_void` only matches a *bare* header ending in `:` (a one-liner
  `func f(): pass` or `=> …` body, or an already-typed header, is left alone — the greedy
  `\(.*\)\s*:\s*$` excludes anything with an arrow between `)` and `:`).

**2. Right-click the return type → type picker (overrides the normal context menu).**
- `ReturnTypeSugar.return_type_span(line)` gives the `{start, end, type}` of the `-> Type` token. In
  `editor_shell._on_editor_context`, if the click column falls in that span, we show
  `ReturnTypeMenu` (a types-only `PopupMenu`, no nav/colour/convert entries) and `return` early — so
  "always and only offers type options".
- The list is `ReturnTypeCatalog.options(...)`: `void` → builtins (no `Variant` — the feature forces
  concrete types) → current-file enums → project classes → **strenums** (own label, but **type =
  `StringName`** since a strenum can't be a real type). Strenum holders aren't double-listed as plain
  classes. Built from engine accessors (`project_class_names`, `strenum_class_names`, the new
  `inner_strenum_names`) + `DocumentScanner.enum_values`.
- Picking applies via `editor_shell._apply_return_type`: `ReturnTypeSugar.replace_return_type` swaps
  the `-> Type`, then `ReturnInserter.with_return` seeds a `return <default>` as the body's last
  statement — but only when the body has **no** `return` yet (conservative; a bare `return` or any
  existing one skips it). A sole `pass` body is replaced; a trailing blank before the next sibling is
  preserved. One whole-buffer `set_document_text` keeps the doc/lint in sync.
- Defaults come from `ReturnDefaults.value_for`: void → "" (no insert), int→`0`, float→`0.0`,
  bool→`false`, String→`""`, StringName→`&""`, NodePath→`^""`, Array→`[]`, Dictionary→`{}`, other
  builtins → `Type()`, object/user/engine types → `null`; an enum defaults to its first member
  (`Enum.MEMBER`, else `0`).

**Layout (SRP, all pure + unit-tested):** `features/return_type_sugar.gd`, `features/return_defaults.gd`,
`features/return_inserter.gd`, `features/return_type_catalog.gd`, `ui/return_type_menu.gd`. Suites:
`return_type_sugar_test` / `return_defaults_test` / `return_inserter_test` / `return_type_catalog_test`
(the Enter-trigger + right-click wiring are integration paths, covered indirectly like the other
sugars). Full suite 451/451 green; EXE rebuilt.

**Follow-up — picker entries coloured by syntax colour.** Each menu entry now carries the editor's
colour for that type (per-name override → category → default), so the list reads like the script.
`PopupMenu` can't tint item text per-row (only a menu-wide `font_color`), so — like the tab swatches —
the colour is shown as a **leading square swatch icon** (`add_icon_item`). `ReturnTypeCatalog` options
gained a `kind` (BUILTIN/ENUM/CLASS/STRENUM; void counts as BUILTIN — the highlighter lists `void`
under `_TYPES`); `editor_shell._return_type_color` maps `kind` → `SyntaxColors.{type,enum,user_class,
strenum}_color`. The swatch texture builder was extracted from `TabStrip` into a shared, cached
`theme/color_swatch.gd` (`ColorSwatch.texture(color, size)`); `TabStrip._swatch` now delegates to it.
Full suite 457/457 green; EXE rebuilt.

---

## 2026-06-21 — typed var-value shorthand (`var x 9 ` → `var x: int = 9`); vector sugar folded in

Generalises the morning's vector sugar (below) into one **`=`-less** typed var-value shorthand, per
the user: writing `var`/`const NAME <value>` — **no `=`, no `:`** — and ending the value with a
**space or Enter** rewrites the declaration to a fully-typed literal. The absence of `=` is the opt-in
signal: it distinguishes the literal shorthand from a reference (`var x = foo`, still handled by
auto-type-by-value on line-leave) and is itself not valid GDScript, so there's nothing to clobber.

**Value classes** (single token after the name):
`9`→`int 9` · `9.9`→`float 9.9` · `t`/`true`→`bool true`, `f`/`false`→`bool false` ·
`v2,4`→`Vector2i Vector2i(2,4)` (2/3/4 comps, `.`→float variant) · any identifier-like word →
`StringName &"word"` (project convention — never plain `String`).

**The `=` vector form was dropped.** `var x = v2,4 ` is no longer the trigger; it's now `var x v2,4 `.
(Supersedes the entry directly below, which shipped the `=`-only Vector2/3/4 form earlier today.)

**Split.**
- `features/var_value_sugar.gd` (`VarValueSugar.rewrite(line_text) -> {line, caret}` or `{}`):
  matches `^(\s*)(var|const)\s+([A-Za-z_]\w*)\s+(\S+?)\s*$` (trailing trigger space optional, so the
  same helper serves both triggers), classifies the token via `_classify` (bool keywords before the
  StringName fallback, since they're also identifiers), and composes the typed line. Bails (`{}`) on a
  bare decl, an `=`/`:` form, or an unclassifiable token.
- `features/vector_literal_sugar.gd` refactored from a decl-line `rewrite` to a pure token classifier
  `VectorLiteralSugar.classify(token) -> {type, value}` (the vector branch of `_classify`).
- `CodeEditorView`: `_expand_var_value()` (space, in the `_apply_typing_fixes` chain where
  `_expand_vector_literal` was) and `_try_expand_var_value()` (Enter, in the `_gui_input` Enter chain
  alongside trait/strenum expansion) — the Enter path also inserts `\n`+indent ("complete and move on")
  and syncs the document. Gated by `editor/var_value_sugar` (renamed from `editor/vector_literal`).

**Tests.** `tests/unit/var_value_sugar_test.gd` (int/float/bool t·f·true·false/StringName/vector/const/
indent/negative/no-trailing-space, plus `{}` for bare decl / `=` form / `:` form / junk),
`vector_literal_sugar_test.gd` rewritten to cover `classify`, and refreshed e2e cases in
`code_editor_typing_test.gd` (space triggers for int/StringName/bool/vector + a direct Enter case).

## 2026-06-21 — vector-literal typing sugar (`v2,4 ` → `Vector2i(2,4)`) *(superseded — see entry above; the `=` form is gone, vectors now use the `=`-less shorthand)*

A new as-you-type sugar in the same family as `_expand_vector_abbrev` (`v2 `→`Vector2 `) and
`_expand_zero_float`. While writing a declaration `var some_name = v`, typing the values plus a
**trailing space** — `var some_name = v2,4 ` — rewrites the whole line to a fully-typed Vector
construction: `var some_name: Vector2i = Vector2i(2,4)` (so the project's "every var has a concrete
type" rule is satisfied automatically). The trailing space is the trigger.

**Rules (user-chosen scope).** The comma count picks the dimension: 2 values → `Vector2`, 3 →
`Vector3`, 4 → `Vector4`. A `.` in any value picks the float variant (else the `i` variant) — e.g.
`v2.0,4 ` → `Vector2(2.0,4)`, `v1,2,3 ` → `Vector3i(1,2,3)`. **Declaration-only**: it fires solely on
`var`/`const NAME = …` and inserts the `: TypeName` hint; it deliberately does *not* fire in arbitrary
value positions (function args, re-assignments), to avoid false positives. An already-typed hint
(`var p: Vector2 = v2,4 `) is kept, not duplicated.

**Split (pure helper + thin view wiring), like `new_line_sugar`.**
- `features/vector_literal_sugar.gd` (`VectorLiteralSugar.rewrite(line_text) -> {line, caret}` or `{}`):
  matches the declaration with `_re_decl`
  (`^(\s*)(var|const)\s+([A-Za-z_]\w*)\s*(:\s*[\w.\[\]]+)?\s*=\s*v(.+)\s$`), splits/strips/validates
  each value via `_re_number` (`^-?(\d+\.?\d*|\.\d+)$`), requires 2–4 components, then composes the
  typed line. Conservative: any non-declaration / bad value / wrong count returns `{}` so the user's
  text is left untouched.
- `CodeEditorView._expand_vector_literal()` in the `_apply_typing_fixes()` chain right after
  `_expand_vector_abbrev` — they can't collide (abbrev = `v2`+space, no comma; this = a comma list).
  Guards on a trailing space at EOL + not-in-string/comment, then does the standard
  `_suppress_text_signal` whole-line `remove_text`/`insert_text_at_caret` swap, caret at line end.
- Gated by `editor/vector_literal` (`SettingsKeys.VECTOR_LITERAL`, default ON) with a settings-panel
  toggle next to the new-line sugar.

**Tests.** `tests/unit/vector_literal_sugar_test.gd` (pure: 2/3/4-comp, float, const, indent,
negatives, kept hint, normalised inner spaces, and the `{}` bail-outs for non-declaration / 1 or 5
components / non-numeric / no-trailing-space). Plus two e2e cases in `code_editor_typing_test.gd`
driving the real keystroke through the deferred `text_changed` path.

## 2026-06-21 — string-enums: inner-class grouping + parameter binding (autocomplete + validator)

Extends string-enums on two axes the user asked for: (1) **organisation** — group related enums as
inner classes under one container (`Enums.Quality.Rare`) instead of one global `class_name` per enum;
(2) **IDE-side type intelligence** — even though a `StringName` value can't be a real type, treat a
parameter as constrained to a strenum's options for autocomplete + validation. Shipped in three
commits; full gate green each (378 tests).

**Decision context.** A discussion weighed "one file per enum/trait" vs "single file, inner classes."
Key facts that shaped it: a string-enum value is *always* `StringName` (so neither layout makes it a
type — the auto-typer already rewrites `var d := Enums.Quality.Rare` → `: StringName`); the engine
only resolved a global `class_name` holder + a 2-part `Class.member`. The user chose the inner-class
layout (accepting the engine work) and **name-match + optional hint** binding, and **many traits per
file**. Inner-class const access (`Outer.Inner.CONST`) is valid stock GDScript, so the on-disk form
still runs without the IDE.

**1. Inner-class recognition + 3-part resolution** (commit `f6abea2`).
- `DocumentScanner`: `inner_classes` / `inner_class_body` (indent-bounded) / `inner_class_members`;
  `inner_strenum_classes` (an inner `class` with ≥1 `const X: StringName`, via `_re_strenum_const`).
  Added `top_level_symbols` (column-0 decls only) + refactored the per-line extraction into
  `_line_symbol` (now also emits inner classes as `Kind.CLASS`). Tightened `_re_strenum_holder` to
  **column 0** so an indented inner `const all` no longer marks the container as a top-level holder.
- `ProjectClassIndex`: a separate `_inner_strenum` map of qualified names (`Enums.Quality`) with
  `is_inner_strenum` / `inner_strenum_names`, stale-swept by container prefix on re-edit. Kept legacy
  `_strenum` untouched so tab/symbol colouring didn't regress.
- `CompletionEngine._collect_members`: a dotted type resolves as native `enum` first, else as an
  inner-class strenum (`_inner_strenum_members`); `_collect_members` now reads `top_level_symbols` and
  qualifies inner `ENUM`/`CLASS` items so `Enums.` → `Quality` and `Enums.Quality.` → `Rare/Epic`.
  Auto-type-by-value follows the 3-part chain for free.

**4. F12 + colouring for inner enums** (the "full pack", commit below).
- F12 on an inner member: `CompletionEngine._locate_member` now routes a dotted `Container.Inner` type
  to `_locate_inner_member`, which finds the const's line via `DocumentScanner.inner_member_line`
  (scoped to the inner class body, so a member name reused across inner classes resolves correctly).
- Colouring: `strenum_highlight_names()` adds inner-enum **leaf** names (`Enums.Quality` → `Quality`)
  to the highlighter's strenum keyword colours (whole-word colouring can't see the container — same
  behaviour/limitation as a top-level holder); `editor_shell._make_highlighter` uses it.
- Bonus fix: both `locate_definition` and `native_symbol_at` extracted the receiver as `before` minus
  the trailing dot, which broke on any line with a prefix (`var q := Enums.Quality.|Rare` → receiver
  `var q := Enums.Quality`). Now they use `_chain_expression(before)` to take only the trailing chain,
  so member-access F12/hover works on assignment and argument lines too (regression test added).

**2. Parameter binding → call-argument autocomplete** (commit `142af75`).
- `DocumentScanner.func_params` (depth-aware split via `_split_top_level`, names + outer types) and
  `strenum_hint` (reads `## @strenum param: Enum` lines above the func).
- `CompletionEngine`: `_argument_context` (bracket-balanced left-scan to the call's open paren + arg
  index; bails inside an array/dict literal), `_resolve_call`/`_type_call` (params from the current
  file or a receiver's project type up its extends chain), `_param_strenum` (hint wins, else
  case-insensitive leaf name-match), wired into `complete()` before the global fallback. Only
  `StringName`/untyped params are eligible; items insert the fully-qualified `Enums.Quality.Rare`.

**3. Validator lint** (commit `a992c89`).
- `features/strenum_arg_lint.gd` (`StrenumArgLint`): for each dotted reference in masked code, asks
  `CompletionEngine.expected_strenum_at` what the argument should be; flags a wrong-enum or non-member
  reference. **Conservative** — only acts on tokens whose leading part is a known strenum, so
  variables/literals/plain chains never false-positive. Emitted as a WARNING under the lint gate.
- New public engine queries it reuses: `expected_strenum_at`, `is_known_strenum`,
  `strenum_member_values`. `DiagnosticsController` gains a `_strenum` source merged alongside
  compiler/lint/trait/shadow, fed via `set_strenum_engine` (null-safe); `editor_shell` injects the
  engine (intel is set up before diagnostics).

**Sugar + traits.** `StringEnumExpander.expand` is now indentation-aware (top-level → global holder,
indented → inner `class` at the same indent, leaf-prefixed values); `_try_expand_strenum` is unchanged
(it inserts the returned text, which now carries its own indent). Traits: the many-per-file layout
needed **no code change** — `TraitBlockParser` already returns every block and `TraitIndex.update_file`
drops-by-path then re-scans; added a regression test pinning multi-trait registration + per-trait drop.

## 2026-06-20 — engine documentation v2: bundled prose + rich-text doc tabs (supersedes v1 below)

The first cut (v1, next entry) sourced docs from runtime **ClassDB**, which carries structure but
**no prose** — and, crucially, ClassDB has no entries for **builtin/Variant types** (`String`,
`Vector2`, `int`…) or globals, so F12/hover on the most common things (the user's `String` repro) did
nothing. Confirmed the engine binary exports empty `<description>` blocks via `--doctool` (0 files with
prose). The authored documentation lives only in the Godot **source repo**, so v2 bundles it.

**Bundling.** A blobless sparse clone of `godotengine/godot` at tag `4.6.1-stable` pulls just
`doc/classes/*.xml` + `modules/*/doc_classes/*.xml` (real prose; `Sprite2D` 6 KB vs 2 KB from doctool),
flattened into `res://docs/classes/` — 1058 files, ~12 MB (covers classes, builtins, `@GlobalScope`,
`@GDScript`). `export_presets.cfg` gains `include_filter="docs/classes/*.xml"` so they pack into the PCK
(EXE 100 → 108 MB). Loaded lazily per class at runtime (no startup cost, no preprocessing step).

**New classes (SRP).**
- `intel/doc_xml_source.gd` (`DocXmlSource`, static) — parses one class XML on demand (`XMLParser`) into
  a `ClassDocPage`: brief/description + members (each `ClassMemberDoc` with kind, signature built from
  the XML types, and raw doc-markup `description`). Caches pages; `member()`/`declaring_class()` walk the
  `inherits` chain; `global_owner()` indexes `@GlobalScope`/`@GDScript` so bare globals resolve.
  Schema gotchas handled: methods/signals carry prose in a nested `<description>`, members/constants as
  the element's own text; the common leading-tab indent is stripped while relative (code) indent is kept.
- `features/doc_markup.gd` (`DocMarkup`, static) — converts Godot doc markup → RichTextLabel BBCode:
  code blocks ([codeblocks]/[gdscript] kept, [csharp] dropped), inline [code], cross-refs
  ([Class]/[method x]/[member x]/[param x]/… → coloured names), passthrough [b]/[i]/[u]/[url],
  [br]/[lb]/[rb]. Consumes code regions literally so `arr[0]` inside code isn't mis-parsed as a tag.
- `features/doc_page_render.gd` (`DocPageRender`, static) — `ClassDocPage` → the doc tab's BBCode
  (title + inheritance + description, then a section per kind, each member = coloured declaration +
  prose). `member_block` reused per member.
- `ui/doc_page_view.gd` (`DocPageView` extends PanelContainer) — the rich-text tab: a scrolling,
  selectable RichTextLabel. Hosted in an EditorGroup's editor-host but tracked in a **separate**
  `doc_views` dict (it isn't a CodeEditorView), so the code-view iterations (theme/save/session) skip it
  for free. `EditorGroup.active_doc_view` mirrors `active_view` (which is null while a doc page shows);
  `has()`/`is_empty()` account for both. The shell branches `_on_document_opened/_on_active_changed/
  _on_document_closed` on `_is_doc_path`; `_open_doc_tab` renders BBCode and opens it under the
  `godot-doc://` synthetic path (still skipped from indexing/diagnostics/auto-save/session as in v1).
- `intel/class_member_doc.gd` / `intel/class_doc_page.gd` carry the prose now; `ClassMemberDoc.
  declaration_line()` is the shared member format (doc tab + hover card). `SymbolCard` gained the prose.

**Resolution.** `CompletionEngine.native_symbol_at` now gates on `DocXmlSource.has(name)` (covers
builtins), resolves member access to the **declaring** class (so F12 on `sprite.position` opens
`Node2D`), and falls back to `global_owner` for bare `print`/`sin`. This fixes the `String` repro.

**Removed (superseded):** `intel/class_doc_index.gd` (ClassDB builder), `features/class_doc_text.gd`
(code-buffer renderer), and the read-only-CodeEditorView doc path (`CodeEditorView.make_read_only` /
`LineCommentGutter.suppress`) + their tests.

**Verification.** Parse-clean; suite 310/310 (new: `doc_markup`, `doc_xml_source`, `doc_page_render`,
rewritten `symbol_card` + `native_doc_resolve`); headless main-scene boot clean; a headless snapshot of
a `DocPageView` (String page) + hover cards rendered correctly (rich text, prose, colours); EXE rebuilt
108 MB (docs packed). The hover/CodeEditorView custom-tooltip infra from v1 is unchanged.

Known v2 limitations: F12 to a member opens the owner page at the top (no scroll-to-member in the
RichTextLabel yet); cross-reference names are coloured but not yet clickable.

---

## 2026-06-20 — engine documentation v1 (SUPERSEDED by v2 above): ClassDB-only, structure-only

Implements the `TODO.md` "Access to GD Script documentation" item. **Decision (user-chosen):** source
docs from **runtime ClassDB introspection only** — no bundled `doc/classes/*.xml`, no online fetch, no
browser hand-off. The runtime exposes *structure* (inheritance, property types, method/signal
signatures, constants/enums) but **no prose**, so the reference is structure-only. Bundling the XML for
prose was considered and deferred (a build step + a few MB in the PCK); an online deep-link could layer
on later. Both halves are fully offline.

**Why a read-only `CodeEditorView`, not a new tab kind.** The tab/group/session pipeline is entirely
file-path-keyed. Rather than invent a parallel "doc tab" content type (blast radius across
DocumentStore / EditorGroup / TabStrip / session), a doc tab is a normal document opened under a
**synthetic path** `godot-doc://<Class>` whose text is a ClassDB-rendered, GDScript-ish reference. It
reuses the whole pipeline — syntax highlighting (signatures look like code), scrolling, and **Ctrl+F
within the reference** — for free. The view is flipped read-only (`CodeEditorView.make_read_only`:
`editable=false`, completion off, comment affordance suppressed via `LineCommentGutter.suppress`).

**New focused classes (SRP):**
- `intel/class_member_doc.gd` (`ClassMemberDoc`, data) — one member: `kind` (METHOD/PROPERTY/SIGNAL/
  CONSTANT/ENUM), `member_name`, `signature` tail, `declared_in`, `type_name`, `is_static`.
- `intel/class_doc_page.gd` (`ClassDocPage`, data) — `cls`, `chain` (parent→Object), `members` (own +
  inherited, each tagged with its declaring class). `members_of_kind()`.
- `intel/class_doc_index.gd` (`ClassDocIndex`, static) — the ClassDB→docs builder. `page(cls)` (cached)
  collects each class in the chain's **own** members (`class_get_*_list(cls, true)`); `member(cls,name)`
  walks the chain for a single member (priority method→property→signal→enum→constant); `declaring_class`
  returns the real owner; `inheritance_chain`. Enum-member constants are listed under the enum, not as
  bare constants. Reuses `VariantTypeNames` for type strings (same as `ClassDbIndex`).
- `features/class_doc_text.gd` (`ClassDocText`, static) — renders a page to the tab's plain text
  (`# Class` / `# Inherits: A < B` / `# ── Properties ──` … with `# from X` dividers for inherited
  members). `member_line(d)` is the **single source of truth** for one member's line (`var x: T`,
  `func f(...) -> R`, `signal s(...)`, `const K = n`, `enum E { … }`) — reused by the hover card so the
  tab and card never drift.
- `features/symbol_card.gd` (`SymbolCard`, static) — BBCode for the hover panel, palette from
  `ThemeProvider`. `member(doc)` = bold `Owner.member` + dim kind label + `[code]member_line[/code]`;
  `cls(name, chain)` for a bare class.

**Resolution.** `CompletionEngine.native_symbol_at(text, _path, line, col) -> {cls, member}` (sibling to
`locate_definition`, reuses its private `_expression_type`/`_self_base`/`_identifier_at`): a `recv.member`
on a native-typed receiver → `{recv_type, member}`; a project/self receiver whose member is inherited
from a native ancestor → `{declaring_native_class, member}` (via `_native_ancestor` walking `extends` to
the first ClassDB class); a bare native class name → `{cls, ""}`; a bare self-member inherited from the
script's native base. Returns `{}` for project/local symbols (so F12 still prefers source). Tested in
`tests/unit/native_doc_resolve_test.gd`.

**Hover (decoupled like the trait provider).** `CodeEditorView.set_hover_provider(cb)` holds a
`(line,col)->BBCode` Callable; the shell binds `_hover_card_bbcode`. `_get_tooltip` returns the
diagnostic message on a flagged line (plain) else the provider's card; `_make_custom_tooltip` wraps it
in a styled `PanelContainer`+`RichTextLabel` (`bbcode_enabled` only for cards — diagnostics stay plain,
tracked by `_tooltip_is_card`).

**Shell wiring (`editor_shell.gd`).** F12 (`_go_to_definition`) tries `locate_definition` first, then
`native_symbol_at` → `_open_doc_tab(cls, member)` (renders + `store.open(godot-doc://Class)`, scrolls to
the member by name). `const DOC_SCHEME := "godot-doc://"`; one predicate `_is_doc_path()` gates the few
seams so doc-awareness doesn't sprawl: skip `refresh_file` on open, skip compile/lint on activate, skip
session persistence (files/active/carets), and a read-only branch in `_create_view` (no edit/validation
wiring; only focus + caret + drop + the hover provider on real views). Read-only never modifies → auto-
save naturally skips; `class_name_at_path` returns "" for synthetic paths → no tab swatch.

**Verification.** Parse-clean; full suite 301/301 (24 new across the four test files above); headless
main-scene boot clean (no SCRIPT ERROR); release EXE rebuilt. Added two `DocsCatalog` (Alt+Home) entries.

---

## 2026-06-20 — doc comments (`##`): distinct colour + rich-text live preview

Two parts, both gated/customizable.

**1. Distinct colour for `##` vs `#`.** Plain comments and doc comments are now separate syntax
targets. `ThemeProvider.DOC_COMMENT` = `#629755` (Darcula doc-comment green), distinct from
`COMMENT` grey. New store categories `SyntaxColorStore.CAT_COMMENT` / `CAT_DOC_COMMENT`, resolvers
`SyntaxColors.comment_color()` / `doc_comment_color()`, and both added to `SyntaxColorCatalog`
(labels "Comments" / "Doc comments") so they're user-overridable in the Editor-colours menu.
`GdScriptHighlighterFactory` adds a `##` colour region alongside `#`; CodeHighlighter sorts regions
by start-key length **descending**, so `##` is matched before `#` regardless of add order — a `##`
line never falls through to the plain-comment colour.

**2. Rich-text live preview on unfocused `##` lines.** CodeEdit can't render rich text or conceal
characters inline, so this is an overlay (the realistic technique):
- `features/doc_comment_markup.gd` (`DocCommentMarkup`, pure/static) parses a doc line into
  `Array[DocCommentSegment]` (`features/doc_comment_segment.gd`, the "struct" convention), concealing
  Godot BBCode tags `[code] [b] [i] [u] [color=…]`. Returns `[]` for a non-doc line **or** a doc line
  with no recognized tag (nothing to conceal → leave it to CodeEdit, no overdraw). Unknown brackets
  (`[note]`) stay literal. Fully unit-tested (`tests/unit/doc_comment_markup_test.gd`).
- `ui/doc_comment_renderer.gd` (`DocCommentRenderer` extends Control, SRP: rendering only, never
  mutates the buffer) is `attach`ed over each `CodeEditorView` in `_ready` (mirrors `LineCommentGutter`),
  `mouse_filter = IGNORE`. In `_draw` it walks the visible lines, skips the caret line (which shows raw
  markup) and non-doc lines, positions each via `get_rect_at_line_column(line, indent)` (handles tabs/
  h-scroll), paints `ThemeProvider.PANEL` over the raw text, then draws the styled segments. Faux
  bold/italic via cached `FontVariation` (embolden / skew); `[code]` runs get a `SURFACE` chip +
  `STRING_NAME` colour; `[color=…]` uses the parsed colour. Redraws on caret/scroll(v+h)/resize/
  text-changed.
- Gated by `editor/doc_comment_preview` (default on), exposed in the Settings panel and live-applied
  via `refresh_line_decorations()` (routed through `_on_setting_changed`, which also `queue_redraw`s
  the renderer).

Verify: parse check clean; `tests\run_tests.ps1` 276/276; EXE rebuilt.

---

## 2026-06-20 — current-line highlight + line comment toggle (button, shortcut, double-Ctrl)

IDE-style focused-line affordances, all customizable in the Settings panel.

- **Current-line highlight.** `CodeEditorView._configure` now sets `highlight_current_line` from
  `editor/highlight_current_line` (default on). The `current_line_color` override
  (`ThemeProvider.CURRENT_LINE`) was already present; only the enable flag was missing.
- **Comment toggle logic** = new pure helper `features/comment_toggle.gd` (`CommentToggle`, static,
  no editor state → unit-tested in isolation). Operates on plain line strings: `is_commented`,
  `comment_line` (inserts `# ` at the first non-whitespace col, indentation preserved),
  `uncomment_line` (strips leading `#` + one optional space), `should_comment` (block direction:
  comment if ANY non-blank line isn't commented, else uncomment), `toggle` (whole block as one unit,
  blanks skipped when commenting), and `selection_range(has_sel, caret, from, to, to_col)` → the
  inclusive `[first,last]` target (a col-0 selection tail drops its trailing line, editor-standard).
- **The edit** lives in `CodeEditorView.toggle_comment()`: computes the range via
  `CommentToggle.selection_range`, rewrites each line with `set_line` (suppressing the text signal),
  re-selects the block / re-clamps the caret, then reports a normal edit (`text_edited`) so
  tab-dirty/auto-save/lint react. Skips a fully read-only trait-mirror range (`_range_in_mirror`,
  parallel to the existing `_caret_in_mirror` edit guard).
- **The button** = new `ui/line_comment_gutter.gd` (`LineCommentGutter` extends `Button`, SRP: just
  the affordance + placement + glyph). Created in `CodeEditorView._ready` and `attach`ed as a child
  overlay; follows the focused line via `get_rect_at_line_column(line,0)` and tracks
  `caret_changed`/`text_changed`/`resized`/the v-scrollbar `value_changed`. Pinned to the right edge
  just inside the scrollbar (`size.x - width - vscroll.size.x - margin`); hides when the line scrolls
  off-screen or the feature is off. Glyph is `#`, tinted dim (will comment) vs accent (will
  uncomment) with a matching tooltip; `focus_mode = NONE` so clicking never steals editor focus. It
  references **only** `CodeEdit`/`CommentToggle` (typed `_view: CodeEdit`), NOT `CodeEditorView`, to
  avoid a cyclic `class_name` dependency. Emits `toggle_requested` upward → the view's
  `toggle_comment`. Gated by `editor/line_comment_button`.
- **Shortcuts.** New `ShortcutActions.TOGGLE_COMMENT`, default `Ctrl+/` (rebindable through the
  existing capture UI). **Plus** a double-tap-Ctrl gesture (default), which the packed-keycode
  registry can't express (a lone modifier isn't a keycode+mods) — so it's detected in
  `EditorShell._detect_double_ctrl`: the second of two lone-Ctrl presses within 400 ms, where any
  non-Ctrl key (incl. a real `Ctrl+<key>` combo) breaks the chord so existing shortcuts aren't eaten.
  Gated by `editor/double_ctrl_comment`. Both paths call `_toggle_comment_active` → the active view.
- **Settings panel** gained three Editor toggles (highlight current line / line comment button /
  double-Ctrl). The shell's `_on_setting_changed` re-applies the two decoration toggles live across
  all open views via `CodeEditorView.refresh_line_decorations()`.
- **Tests:** `tests/unit/comment_toggle_test.gd` (pure logic — comment/uncomment/round-trip/block
  direction/selection-range edges) and `tests/unit/code_editor_view_comment_test.gd` (node test:
  single line + block selection + already-commented-block uncomment against a real CodeEdit buffer).

## 2026-06-20 — class colours on tabs (swatch) + FileSystem rows

Carry a file's `class_name` colour out of the editor into the tab strip and the file panel, so a
class reads with the same colour everywhere.

- **File panel** (`ProjectFileTree`, a `Tree`): file rows now tint to their class colour instead of
  the depth "rainbow" colour when the file declares a `class_name`. Injected resolver
  `set_class_color_resolver(path -> Color)` (transparent = no class); `_leaf_color()` picks class vs
  depth colour (hidden rows still dim to alpha 0.4). Added `recolor()` — re-tints existing items in
  place (no disk rebuild, preserves expand/scroll) for the frequent paths; structural changes still
  use `refresh()`.
- **Tabs** (`TabStrip`): **GOTCHA — `TabBar` has no per-tab font-colour API** (verified: only
  `set_tab_icon`/`set_tab_title`/… — no colour setter). So the class colour shows as a small square
  **swatch icon** via `set_tab_icon` (10px `ImageTexture`, cached by colour in a static dict;
  `Dictionary[Color, ImageTexture]` keys are fine). `set_color_resolver` + `_apply_color_icon`
  (no class_name -> no icon) + `refresh_icons()`.
- **Plumbing:** `ProjectClassIndex` gained an O(1) reverse map `_name_by_path` →
  `class_name_of_path()` + `is_strenum()`, exposed as `CompletionEngine.class_name_at_path()` /
  `is_strenum_path()`. Shell `_class_color_for_path()` mirrors the highlighter (strenum holders →
  `strenum_color`, else `user_class_color`, honouring per-name overrides) and is wired into both the
  tree (at creation) and every group's tab strip (`_register_group`). Refresh split:
  `_recolor_class_ui()` (in place — used on save/autosave + live colour preview; never rebuilds the
  tree mid-typing) vs `_refresh_class_colors()` (full tree rebuild — only on reindex/structural
  change). `_on_folder_selected` reordered to build the class index **before** populating the tree so
  rows resolve their colour on the first pass.

Tests added: `ProjectClassIndex` reverse lookup/strenum, engine pass-throughs, and node suites
`tab_strip_test` / `project_file_tree_test` (swatch presence + row tinting + in-place recolor). Full
suite 249 green; EXE rebuilt.

---

## 2026-06-20 — distinct colours for const names + String vs StringName literals

Two syntax-colour distinctions the highlighter previously collapsed:

- **Const names** were drawn with `number_color` (bright blue `NUMBER 6cb6ff`),
  making them read like numeric literals. Now they use a dedicated, gray-ish
  `ThemeProvider.CONSTANT 8a9199` — near the variable-name text colour
  (`FG a9b7c6`) but desaturated/dimmer so consts and locals are still tellable
  apart. Wired through `SyntaxColors.constant_color()` (new `CAT_CONSTANT`
  category) in `gdscript_highlighter_factory._color_document_symbols`.
- **String vs StringName literals** both used `ThemeProvider.STRING` (green), so a
  `&"…"` and a `"…"` looked identical. StringName literals now get their own
  `ThemeProvider.STRING_NAME 4ec9b0` (teal); plain Strings keep the green. The
  four `add_color_region` calls split into `string_color()` (`"`/`'`) and
  `string_name_color()` (`&"`/`&'`), each backed by a new category (`CAT_STRING`,
  `CAT_STRING_NAME`).

All three new categories are user-customisable: added to `SyntaxColorCatalog`
(ids/labels/examples) so they appear in the right-click **Editor colours** submenu
and flow through the existing colour-picker + per-category override cascade. Tests
added to `syntax_colors_test.gd` and `syntax_color_catalog_test.gd`; full suite 239
green; EXE rebuilt.

---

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

### DONE (2026-06-16) — match-on-enum case completion (Rider "fill switch")
Inside a `match <subject>:` block whose subject resolves to an enum, completion offers **all the
enum's entries fully-qualified** (`Direction.NORTH`, …) as case suggestions, ranked first.
`CompletionEngine`: `complete()` (restructured to early-return for type/chain positions) prepends
`_match_case_completions` to the global pool. `_match_subject(text, line)` walks up to the first
line at a *smaller* indent (`_indent_of`) and returns its `match …:` subject (regex
`_re_match_header`) or "" if that line isn't a match header; `_expression_type` resolves the
subject's type; `_enum_cases` yields `EnumName.VALUE` items (current-doc enum via
`DocumentScanner.enum_values`, or `Class.Enum.VALUE` via the project index). No false positives
outside a match or for non-enum subjects. Verified (unit, current-doc + cross-class).

### DONE (2026-06-16) — fill ALL match cases (Ctrl+. context action)
`Ctrl+.` (the same `QUICK_FIX` action) is now a general **context action**: it first tries a lint
auto-fix on the caret line, and if none applies and the caret is on/inside a `match <enum>:` block,
it **generates a `pass`-bodied case branch for every enum value not already present**. Pieces:
`CompletionEngine.match_header_line(text, caret)` (returns the enclosing `match …:` line — walks up
*descending through* intervening case/body indents, so it works from the header or deep inside a
nested block) + `match_case_values(text, header)` (the qualified values, reusing `_enum_cases`);
`features/match_fill.gd` (PURE) splices the missing cases after the last body line of the block
(skips values already written, no duplicates) and returns `{text, caret_line}` (caret on the first
new `pass`); shell `_fill_match_cases` applies it via `set_document_text`. Verified: header
detection (own line / deep-nested / none), value resolution, full + partial + all-present fills, and
an e2e (Ctrl+. on a `match x:` header fills D.A/D.B/D.C through the real shell).

### DONE (2026-06-16) — dotted type capture (`var d: GE.DIRECTION`, `-> Foo.Bar`)
`DocumentScanner` type captures (`_re_var`, `_re_const`, `_re_func` return, and `var_type`'s
re_typed) now use `[A-Za-z_][\w.]*` instead of a single identifier, so a **dotted type resolves to
its full name** (`GE.DIRECTION`, `Foo.Inner`) instead of just the first segment (`GE`). `[\w.]`
stops at `[`, so a typed collection still captures the outer type (`Array[int]` → `Array`); simple
types are unchanged. This is what makes the match-on-enum feature (and any chain on a
`Class.Enum`/nested type) work for the project's common `Class.Enum` style. Verified: var/const/func
dotted + simple + collection captures, and cross-class `match` cases. Trade-off: `enum_var.` now
lists the enum's values rather than the class's members — semantically it's an int, but dotting an
enum value is rare and the common cases win.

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
GOTCHA: `--editor --quit` can exit 0 WITH script parse errors — check **stderr**, not
just the exit code, when validating.

---

# Roadmap (TODO.md) — decisions & progress

Full evaluation/roadmap (5 phases): `~/.claude/plans/lets-design-this-godot-keen-mountain.md`.

## Phase 1 — Language differentiator

**DECISION: `struct` = plain GDScript classes (no struct keyword, no Dictionary masking).**
Why: a Dictionary is *also* a reference type, so a Dictionary backend gives **no
value-semantics advantage** over a class — it only adds a huge masking burden (every
`p.x` ↔ `p[&"x"]` site). A plain class gives `p.x` + autocomplete + type-safety
**natively** in stock Godot, and the `intel/` engine already resolves `class_name`
members today. So `class_name Debuff` ("waiting for struct support") just needs typed
`var` fields. The XL struct centerpiece is therefore **dropped**; masking is off the
critical path. (Godot has no true value types for custom data anyway — Dictionary/Array/
class are all reference types.)

**DONE — one-line returning func (`=>`).** Pure typing transform (no masking): typing
`=>` at the end of a func signature → `: return ` with caret after `return `. GDScript
natively allows one-line bodies (verified: `func f(): return x` parses), so the result
runs in stock Godot. `CodeEditorView._expand_oneline_func` (regex `_re_oneline_func`),
runs first in `_apply_typing_fixes`; preserves an existing `-> Type`; skipped in
strings/comments. Limit: typed-Dictionary return types (`-> Dictionary[K, V]`) with a
comma aren't matched by the signature regex.

**DONE (sugar) / string-enums.** A string-enum = a global `class_name` holding
`StringName` consts, accessed by name (`Direction.south`); values are StringName.
Sugar shipped: `StringEnumExpander` + `CodeEditorView._try_expand_strenum` (on Enter).
`Direction.` value completion already works (class-member completion). Verified the
generated holder parses in stock Godot. String-enum var-level type-safety was superseded by auto-type-by-value (below): a
`var bp := BodyPart.head` is rewritten to `var bp: StringName = BodyPart.head`, so `bp.`
correctly offers StringName members (the old wrong-`Direction`-instance inference is moot).
Deeper "constrained-to-Direction-values" tracking is intentionally NOT done (no native
GDScript way to type a var as a string-enum). Original spec below.

**DONE — auto type-by-value.** On line-leave (or focus-out), an untyped/inferred
`var`/`const` is rewritten to an explicit type inferred from its value:
`var v := Vector2(1,2)` → `var v: Vector2 = Vector2(1,2)`. `CompletionEngine.infer_type`
/ `rewrite_untyped_declaration` (literals, `Type(...)`/`Type.new()`, and clean
identifier/member/call chains via the existing resolver; skips operators/indexing/
comments and already-typed lines). Driven by `CodeEditorView.line_left` →
`AutoTypeController` (deferred) → `CodeEditorView.apply_explicit_type` (`set_line`).
Toggle `editor/auto_type_by_value` (default on). Caveat: the inferred type is exact
(e.g. `Sprite2D`, not `Node2D`) — standard typed-language narrowing.

### DONE (2026-06-15) — Traits (synced `#region` mixins; the interface replacement)
**Decision (supersedes the dropped `@implements` idea):** a "trait" = a shared code block
kept in sync across files via named `#region`s. It is a **trait/mixin** (shares concrete
code), NOT an interface (no contract/conformance). Pure GDScript — regions are comments, so
the mirrored code runs in stock Godot; all magic is IDE-side.
- **Source of truth:** a trait is **defined in its own `.gd` file** as
  `#region @trait Name` … `#endregion`. Implementers carry a **read-only copy** whose header
  records the source: `#region @trait Name (from res://path.gd)`. The `(from …)` suffix is
  the discriminator (definition vs mirror) and the re-sync/jump anchor.
- **Option A — self-contained traits** (chosen): a trait references only its own vars/methods
  + engine API (the def file parses standalone). Option B (traits that call required host
  members → conformance check) is deferred to the diagnostics phase.
- **Vars allowed.** A trait may declare `var`s with defaults (no `_init` in a trait v1).
  Member-name collisions with the host (or another trait) are a duplicate-decl parse error —
  the collision/conformance **diagnostic is future work** (rides Phase 5).
- **Import:** typing `#t` (optionally `#t Partial`) on a line offers a trait menu
  (completion popup); on Enter, `#t Name` expands to the read-only mirror block.
- **Sync model:** on **save of a trait-definition file**, every mirror project-wide is
  re-synced to the canonical body (open tabs updated + persisted, closed files written +
  re-indexed). Re-entrancy guarded (`TraitController._propagating`).
- **Read-only:** edits aimed inside a mirror **body** are swallowed in `_gui_input`
  (`_caret_in_mirror` + `_is_editing_key`); the `#region`/`#endregion` marker lines stay
  editable so a mirror can be removed. Best-effort (covers typing/Backspace/Delete/Enter/
  Tab/paste/cut); selection-spanning edits not guarded.
- **SRP pieces:** `intel/trait_block.gd` (data), `intel/trait_block_parser.gd` (pure parse of
  `@trait` blocks → defs/mirrors + spans), `intel/trait_index.gd` (project catalog of
  definitions = source of truth), `features/trait_mirror.gd` (pure: block text + `#t`
  recognition), `features/trait_sync.gd` (pure: rewrite a file's mirrors from a name→body
  map), `features/trait_controller.gd` (Node: menu/expand/propagate, injected IO callables).
  `CodeEditorView` emits `trait_import_requested`/`trait_expand_requested`, holds a trait-name
  provider + mirror ranges, and gains `insert_trait_block`. Gated by `editor/traits_enabled`
  (default on; settings toggle). Wired in shell: `_setup_traits`, `_persist` →
  `on_file_saved`, rebuilt on folder change.
- **Verified:** pure-layer unit tests (parser/mirror/sync/index) + an e2e through the real
  shell — `#t Damageable`+Enter inserts the mirror; editing+saving the def re-syncs the open
  host's mirror; read-only covers the body line, not the markers. Final parse-check clean.
- **Known limits / next:** Option B (required-host-members + conformance warning), collision
  diagnostic, orphan/rename handling of dangling mirrors, and a detach/override escape hatch
  are all deferred (most are diagnostics-phase work). `#t` menu shows after the first letter
  (CodeEdit empty-word popup needs a prefix char); two-Enter to expand when the popup is open
  (consistent with the strenum expander).

## Phase 2 — Editor foundation

**DONE — auto-save.** Debounced: ~1.5s after the last edit, modified documents are
written to disk. `features/auto_save_controller.gd` (Node; owns only the debounce
Timer, emits `save_due`; gated by `editor/auto_save`, default on) →
`EditorShell._autosave_modified` → `_persist` → `documents/document_saver.gd`
(`save_to_disk`, single-responsibility file write) + `mark_saved` + engine refresh +
highlighter rebuild. `_save_active` (Ctrl+S / Save button) reuses `_persist`. Verified
e2e: an edit is on disk ~1.5s later and the `*` dirty flag clears.

**DONE — enhanced tab controls (VSCode-style preview tab).**
- `ProjectFileTree._gui_input` maps mouse buttons → `file_requested(path, Mode)`:
  LEFT=PREVIEW, MIDDLE=NEW_TAB, RIGHT=FOCUS_OR_OPEN; double-click/Enter (`item_activated`)
  =NEW_TAB. Folder rows fall through to the Tree (expand/collapse).
- `TabStrip._gui_input`: MIDDLE-click a tab → `tab_close_requested` (via `get_tab_idx_at_point`).
- Shell preview state machine (`_preview_path`): left-click opens in ONE reusable preview
  tab (closing the previous preview); middle/double opens a permanent tab; editing a
  preview (`_on_view_edited`) or closing it promotes/clears it; permanent tabs are never
  auto-closed. Verified headless: preview reuse, permanent-keep, promote-on-edit all pass.
  (Mouse-button *dispatch* itself not headless-tested — verify by clicking.)
- **Sugar** (one-way expand, like `=>`): `strenum Direction: north, south, east, west`
  → generates `class_name Direction` + `const north: StringName = &"direction_north"` …
  + `const all: Array[StringName] = [north, south, …]`. Value =
  `to_snake_case(EnumName) + "_" + to_snake_case(member)` — **prefixed** to avoid
  Dictionary-key collisions (matches the `BodyPart`/`body_part_head` convention). Const
  name preserves the member as typed.
- **IDE:** recognize these holders as enums (complete `Direction.` → its values); track a
  var assigned a `Direction.*` value as a "Direction" for completion + type-safety.
- Entry point is the **enum name** (`Direction.`), NOT value-first global completion
  (that was rejected).

**DONE — settings + customizable shortcuts panel.** SRP-decoupled, dark embedded Window.
- `core/shortcut_actions.gd` (+`OPEN_SETTINGS`) — action StringName ids.
- `core/shortcut_defaults.gd` — pure data: default binding per action (packed
  keycode+modifier int, e.g. `KEY_S | KEY_MASK_CTRL`), display order, human labels.
- `core/shortcut_registry.gd` (RefCounted) — single source of truth: loads defaults then
  overrides from `Settings` (section `shortcuts`, keyed by action → packed int);
  `match_action(event)` (compares `event.get_keycode_with_modifiers()`), `display_of`
  (`OS.get_keycode_string`), `rebind`/`reset` (persist + `binding_changed` signal).
- `ui/shortcut_capture_button.gd` (Button) — click to arm, captures the next combo that
  carries a Ctrl/Alt/Meta modifier (bare keys rejected so they can't shadow typing; Esc
  cancels); emits `captured(packed)`. Knows nothing about actions — the panel wires it.
- `ui/settings_panel.gd` (Window) — builds toggle rows (Autocomplete/Auto-save/Auto type/
  Debug logging → `Settings.set_bool`), SpinBox rows (Font/Tab size → `set_int`), and a
  shortcut row per action (capture button + Reset). Presentation only — writes to Settings/
  registry and lets the shell react.
- **Shell wiring**: `_setup_shortcuts()` builds the registry + panel; toolbar gains a
  right-aligned **Settings** button; `_shortcut_input` now dispatches via
  `registry.match_action` (Save/Close/Open File/Open Folder/Open Settings all rebindable,
  Ctrl+, opens settings); `Settings.settings_changed` → `_on_setting_changed` live-applies
  font size (`_apply_theme`), tab size (per-view `indent_size`), debug log
  (`DebugLog.set_enabled`). Autocomplete toggle gates `CompletionController` (early
  `cancel_code_completion`). Verified e2e (normal-scene harness, autoloads active): registry
  match/rebind/persistence-across-fresh-registry/reset all pass; panel opens + renders
  (snapshot). GOTCHA: `--script` runs do NOT register autoload globals (`Settings`) → any
  class referencing an autoload fails to compile there; verify autoload-dependent code via a
  normal scene run (`exe --path <proj> res://scene.tscn`), not `--script`.

## Phase 3 — typing-assistance batch (in progress)

Many small keystroke helpers from TODO.md. Several TODO items hijack normal keystrokes
("quick symbols" 2→@, "auto input shifting" 8→*, auto-spaces around `=`/`:`) and are
flagged "to be discussed" — those are DEFERRED pending a decision on scope/approach (the
`=`/`:` auto-space ones genuinely need a settle-timer, not per-keystroke: distinguishing
`=` assignment from `==` at the instant the first `=` is typed is impossible without
lookahead). Built the unambiguous, low-conflict subset first:

**DONE (batch 2026-06-15) — safe typing transforms + completion polish.**
- **Auto `->` return arrow** (`CodeEditorView._expand_return_arrow`, regex `_re_func_sig`):
  typing `-` right after a func signature's `)` → ` -> ` (caret ready for the type).
  Requires the line to be a `func name(...)` signature (no false-fire on `var x = foo()-`).
- **Auto-zero-float** (`_expand_zero_float`): a second `0` directly after `=` (ignoring
  spaces) → `0.` — `var hp = 0` +`0` → `var hp = 0.`; `var hp = 10` +`0` stays `100`.
  Both run in `_apply_typing_fixes` (after `_complete_func_parens`, before double-space),
  skipped in strings/comments.
- **Hide private members** (`CompletionEngine.hide_private_members`, `_without_private`):
  `_`-prefixed members are dropped on **external** receivers (`obj.`) but kept for the
  script's own members (bare `self.` and global/unqualified completion). Setting
  `editor/hide_private_members` (default on), synced to the engine by the shell + the
  settings panel toggle. (Engine carries a bool prop, set by the shell — engine stays free
  of the `Settings` global so it's still testable without autoloads.)
- **StringName before String** (`_type_completions`): in a type-hint position StringName
  gets `LOC_NATIVE - 1` so it always ranks just above String (project convention).
- VERIFIED e2e: typing transforms driven by real key events (push_input) — note CodeEdit
  emits `text_changed` **deferred** (end of frame), so a synchronous test reads stale text;
  await a frame after the keypress. Engine filters checked against a synthetic user class.

**DONE (batch 2026-06-15) — v2/v2i + Dictionary bracket (`CodeEditorView` transforms).**
- **v2/v2i abbreviations** (`_expand_vector_abbrev` / `_try_vector_token`): `v2`+space →
  `Vector2 `, `v2i` → `Vector2i` (no space needed). Scoped to a **standalone, non-naming**
  token (char before the token is non-word; prefix doesn't end in `var/const/func/class/
  enum/signal` via `_re_naming_tail`, and not a func param name via `_re_func_param_name`)
  so it never clobbers a var named `v2` or a param. Only v2/v2i for now (v3/v3i trivially
  added on request). Limit: `v2i` expands immediately on the `i`, so a value-position
  identifier literally starting `v2i…` would expand — rare, per the explicit spec.
- **`[` → `{` for Dictionary** (`_dict_bracket_to_brace`): typing `[` to start a Dictionary
  declaration's value swaps to `{}` (caret between braces, auto-brace pair handled).
  Triggers only when the prefix is a `var/const NAME: Dictionary…` decl (`_re_dict_decl`)
  AND the `[` directly follows `=` — so indexing (`d[0]`) and non-dict literals are
  untouched. Limit: same-line decl only (cross-line `d = [` would need engine type lookup).

**DONE (batch 2026-06-15) — auto-spaces (settle-timer).** A debounced line re-spacer:
`features/spacing_formatter.gd` (PURE, stateless) normalizes assignment `=` → ` = ` and
`var/const NAME:type` → `NAME: type`; leaves comparison/compound/`:=`/`=>` and (for safety)
any line containing a string/comment untouched. `features/auto_format_controller.gd` (Node,
0.6s debounce, gated by `editor/auto_space`) emits `format_due`; `EditorShell._format_active_line`
runs the formatter on the active line, tracking the caret with a U+FFFF marker (the formatter
only adds/removes spaces, so the marker survives positionally — `EditorShell._CARET_MARK`,
`CodeEditorView.apply_formatted_line`). Settle-timer (not per-keystroke) is what makes `=` vs
`==` reliable: the formatter sees the COMPLETE operator after typing pauses. Verified: 20
formatter unit cases + caret-tracking integration (caret at end/start, idempotent).

**DONE (batch 2026-06-15) — quick-symbols (default OFF).** `CodeEditorView._quick_symbol`:
a digit typed as the first **non-whitespace** char of a line → its US-keyboard shifted symbol
(`_DIGITS`→`_SYMBOLS`, index-aligned: `2`→`@`, `3`→`#`…), for typing `@export`/`#` without
Shift. Gated by `editor/quick_symbols` (default off, since it overrides plain digit-at-line-
start). Verified: off=no-op; on → `@`/`#`, works after indentation, mid-line digits untouched.

**DONE (batch 2026-06-15) — input-shifting (safe subset, default OFF).** User chose the
"logical-ops only" subset. `CodeEditorView._shift_logical_operator`: in an `<operand> `
slot, `7`→`&& ` and `\`→`|| ` (the keys whose Shift form is `&`/`|`). Fires only when the
bare key would be invalid GDScript there (preceding char is an operand `\w`/`)`/`]`/quote +
a space), so it can't eat a number — `x = 7` and `a + 7` keep the digit, `a7` stays an
identifier. Gated by `editor/input_shifting` (default off). Confirmed `&&`/`||`/`!` DO
compile in Godot 4.6 (ran a scene using them).
- **`=`→`+`, `8`→`*` DROPPED** (per the chosen subset): they collide with assignment / the
  digit 8 and can't be safely disambiguated at type-time.
- **`1`→`!` NOT built** even though it was in the chosen subset: a bare `1` is a valid
  number at *every* position where unary `!` also fits (expression starts), so there is no
  context that distinguishes them — shifting it would corrupt `x = 1`. Documented; would
  need a different trigger key if the user still wants a `!` shortcut.

### Phase 3 status: typing-assistance batch COMPLETE
All feasible TODO typing helpers shipped (safe batch + v2/v2i + `[`→`{` + auto-spaces +
quick-symbols + input-shifting `&&`/`||`). Remaining typing-ish ideas are intentionally out:
`=`→`+`/`8`→`*`/`1`→`!` (unsafe, above).

## Phase 4 — navigation & search (in progress)

**DONE (2026-06-15) — find & replace in active tab (Ctrl+F).** SRP split:
- `features/text_search.gd` (PURE, stateless): `find_all(text, query, match_case, whole_word)
  -> Array[Vector2i]` (line,col; non-overlapping) + `replace_all(...)`. Unit-tested
  (case-insensitive / whole-word / match-case / overlap / replace).
- `ui/find_bar.gd` (PanelContainer): find + replace rows, `Aa`/`W` toggles, match count,
  prev/next/close; emits intents + exposes query/replacement/flags. Enter=next,
  Shift+Enter=prev, Esc=close.
- `features/find_controller.gd` (Node): holds the match cursor; on search/next/prev selects +
  `center_viewport_to_caret`; replace one/all via `CodeEditorView.set_document_text`.
- Wired: `ShortcutActions.FIND` (Ctrl+F, rebindable) → `EditorShell._find.open()`; find bar is
  **docked** in `right_vbox` between the tab strip and editor host (hidden until opened).
  GOTCHA: an overlay child of `_editor_host` is drawn UNDER later-added view children, and
  `PRESET_TOP_WIDE` gives a container 0 height at `_ready` — docking in the VBox avoids both.
- Verified: logic (integration test: open/next/wrap/replace-all/whole-word) + a windowed
  Ctrl+F snapshot showing the rendered bar with live match count.

**DONE (2026-06-15) — F12 go-to-definition.** `CompletionEngine.locate_definition(text,
current_path, line, column) -> {path, line}` (or `{}`): extracts the identifier under the
caret (`_identifier_at`); for `receiver.member` resolves the receiver type via the existing
chain machinery then finds the member's decl in that type's source (`_locate_member` walks
the extends chain; `self.` searches the current doc first); for a bare identifier tries
project `class_name` → current-doc decl → inherited self-member. `_decl_line` regex-matches
var/const/func/signal/enum/class[_name] decls. Wired: `ShortcutActions.GO_TO_DEFINITION`
(F12) → `EditorShell._go_to_definition` opens the target file (permanent tab) + moves the
caret. Engine/native members return `{}` (no source to open). The capture button now allows
bare F1–F12 bindings (safe, don't shadow typing). Verified: 6 resolution unit cases + an e2e
(F12 on a usage jumps the caret to the decl line via the real shell).

**DONE (2026-06-15) — Ctrl+Shift+F project-wide search.** SRP split:
- `features/search_match.gd` (data: path/line/column/preview).
- `features/project_search.gd` (PURE): walks the project's `.gd` files (recursing, skipping
  `.`-dirs), reading **live buffer** text via the provider when a file is open else from disk,
  collecting matches via the shared `TextSearch`. Capped at `MAX_RESULTS` (1000).
- `ui/search_panel.gd` (PanelContainer, **docked bottom**, hidden until opened): query +
  `Aa`/`W` toggles + summary + a results `Tree` grouped one row per file (`N: preview`
  children carry the `SearchMatch` as metadata). Enter/toggle = search; double-click/Enter a
  row = activate; Esc = close.
- `features/search_controller.gd` (Node): runs the scan, fills the panel, re-emits an
  activated result as `open_requested(path, line)`.
- Wired: `ShortcutActions.FIND_IN_PROJECT` (Ctrl+Shift+F) → `_search.open()`; result →
  `EditorShell._focus_location` (shared with F12: opens/focuses the file + caret). Root via
  `ProjectFileTree.root_dir()`. Verified: scanner unit test (`extends`→25/21 files,
  whole-word narrows `class` 64→7), a windowed panel snapshot, and an activation e2e
  (clicking a result opens the file at the matched line).

**DONE (2026-06-15) — F2 rename.** Scope chosen by what the symbol IS (no full parser):
- **Project `class_name`** (global, unique) → whole-word, case-sensitive rename across ALL
  project `.gd` files. Open files update their buffer + `_persist`; closed files are written
  to disk + re-indexed (`EditorShell._apply_project_rename`, `_file_text`, `_write_file`).
- **Anything else** (local/member) → whole-word rename in the **current file only** (avoids
  clobbering same-named members of unrelated classes — that needs real semantics).
- Pieces: `CompletionEngine.symbol_at` / `is_project_class` (classify); `features/project_files.gd`
  (pure `gd_files(root)`); reuses `TextSearch.replace_all(whole_word=true)`; `ui/rename_dialog.gd`
  (Window: scope label + prefilled field + Cancel/Rename, validates identifier). Wired:
  `ShortcutActions.RENAME` (F2) → `_rename_symbol` → dialog → `_on_rename_confirmed`. Verified:
  symbol_at/is_project_class, a project rename over a THROWAWAY temp dir (`Foo`→`Bar` across 2
  files; **`Foober` left untouched** = whole-word safe), and a themed dialog snapshot.

### Phase 4 status: navigation & search COMPLETE
Find/replace (Ctrl+F) · go-to-definition (F12) · project search (Ctrl+Shift+F) · rename (F2).
All commands are rebindable in the settings shortcuts panel.

## Phase 5 — diagnostics

**MECHANISM (probed first, 2026-06-15).** There is **no GDScript API for structured parse
errors**: `GDScript.reload()` returns OK / ERR_PARSE_ERROR (43) synchronously (so we can know
*if* a file parses in-process) but exposes no line/message — those only go to stderr. The
**real compiler diagnostics with line + message** come from the CLI:
`<godot> --headless --path <proj> --check-only --script res://file.gd`, which prints (stderr):
```
SCRIPT ERROR: Parse Error: Expected expression for variable initial value after "=".
   at: GDScript::reload (res://file.gd:2)
```
Confirmed `OS.execute()` can spawn this from inside our (headless) app and capture it
(`read_stderr=true`), fast (~0.2–1s). So diagnostics = run `--check-only` as a subprocess.

**DONE (2026-06-15) — live error checking (parse errors → inline marks + problems panel).**
SRP-decomposed:
- `features/diagnostic.gd` (data: severity ERROR/WARNING, **0-based** line, message, file_path,
  res_path).
- `features/diagnostic_parser.gd` (PURE): pairs each `SCRIPT ERROR:` / `WARNING:` message with
  the following `(res://…:line)` location → `Array[Diagnostic]` (line stored 0-based). Ignores
  engine-internal `.cpp` frames + the "Failed to load script" summary (no `res://` location).
- `features/gdscript_checker.gd` (Node): runs `--check-only` on a **background Thread**
  (`OS.execute` + `read_stderr`), `call_deferred`s the result back, emits
  `checked(path, diags)`. **Single worker**: a request mid-check is coalesced (only the latest
  `_pending` re-runs). Filters output to the checked file's own res-path. Guards files outside
  the project root. Exe from setting `editor/diagnostics_exe` (default `OS.get_executable_path()`
  — the editor binary in dev).
- `features/diagnostics_controller.gd` (Node): gates on `editor/diagnostics`, stores latest
  diagnostics per file (so the panel shows everything visited), emits `file_diagnostics_changed`
  + `totals_changed`.
- `ui/code_editor_view.gd` `apply_diagnostics()`: per flagged line, a faint line tint (red
  error / yellow warning `set_line_background_color`) + a **gutter dot** (leftmost icon gutter,
  index 0; textures from `theme/diagnostic_icons.gd`) + the message stored for a **hover
  tooltip** (`_get_tooltip` → `_diag_messages[line]`; `diagnostic_at_line()` exposes it for
  tests). Tracks + clears prior marks. (CodeEdit has no native squiggle; tint+gutter is the
  "highlighted in line"; hover shows *why*.)
- `ui/problems_panel.gd` (PanelContainer, **bottom dock**, auto-shows when problems exist):
  Tree grouped per file, rows `Ln N: message` colored by severity; double-click → jump.
  Toggle `ShortcutActions.TOGGLE_PROBLEMS` (Ctrl+Shift+M, rebindable).
- `ui/status_bar.gd` `set_problem_count(errors, warnings)` — `N ⨯  M △`, blank when clean.
- **Trigger policy** (shell): check the **active file** on focus-change (skipped while
  `_restoring` — avoids a boot-time storm of checks across all session files) and after
  **save** (`_persist`, so the check sees on-disk content). Settings toggle live-applies
  (off → `_clear_all_diagnostics`). Wired in `_setup_diagnostics`; results → inline marks +
  panel + status.
- **Verified:** parser unit cases against the **real** compiler output; an e2e through the shell
  — opening a file with `var x: int =` spawns the real subprocess, lands a diagnostic on line
  index 1, tints the line, auto-opens the panel; a clean file yields none. Final parse-check clean.

**GOTCHA (cost a long debug):** a throwaway e2e *scene* whose script fails to compile leaves the
scene root scriptless → `_ready` never runs and **nothing calls `quit()`**, so the run looks
"hung" forever. Two causes hit here: (1) `editor_shell.gd` has **no `class_name`**, so `shell`
typed as `Control` makes every `shell._x` access a `Variant` — `var d := shell._x.foo()` is a
parse error (`:=` on Variant); use an explicit `var d: T = …`. (2) GDScript **lambdas capture
locals by value** — `someSignal.connect(func(): got = true)` never updates an outer local; use a
**member** var (captured via `self`) for signal flags. When a headless run "hangs", suspect a
script that didn't load before suspecting deadlock — check stderr for `Parse Error`.

**DONE (2026-06-15) — diagnostics UX:** gutter dots + hover-message tooltips (above).

**DONE (2026-06-15) — in-process lint warnings (the "yellow" we feed ourselves).** Since the
compiler won't emit warnings headless, the IDE enforces **its own documented rules** as WARNING
diagnostics. `features/gd_linter.gd` (PURE): per line (comments removed, string interiors masked
to spaces so rules can't fire inside a string/comment — kept quotes still let the string-key rule
see `[""]`), three high-precision rules straight from this file's rules:
- `: Variant` / `-> Variant` → "declare a concrete type" (typed collections `Array[Variant]` are
  NOT flagged — only direct Variant decls).
- `var|const NAME := … .get(` → "`:=` on `.get()` infers Variant" (the CLAUDE.md example;
  `.get_node(`/`.get_child(` and the explicitly-typed `var x: T = d.get(...)` are not flagged).
- `ident["literal"]` subscript → "use a StringName key" (`ident[&"x"]` and `ident[var]` and array
  literals are not flagged).
`DiagnosticsController` now merges **two sources per file** — `_compiler` (red, on save/focus) and
`_lint` (yellow, **debounced 0.4s as you type** via `request_lint`) — emitting/▸counting the union;
`clear_compiler()` / `clear_lints()` are independent (own settings toggles `editor/diagnostics`,
`editor/lint_warnings`). The view applies warnings first so an **error wins** the tint/gutter on a
shared line. Shell: lint on edit (`_on_view_edited`) + focus; both toggles live-apply. Verified: 17
rule-precision unit cases (each rule fires on the bad form, silent on good/adjacent/string/comment
forms) + an integration test (lint+compiler merge per file; clear_lints leaves errors; clear_compiler
empties). **Extend by adding a rule + regex to `GdLinter`** — it's the single home for project-rule lints.

**Probed & ruled out (2026-06-15):**
- **Compiler warnings ("yellow")** are **not reachable headless**: `--check-only` emits no
  `WARNING:` lines even with `debug/gdscript/warnings/*` enabled in project.godot (warnings are
  an editor/LSP-tools path). So yellow diagnostics would need our own in-process lints, not the
  compiler. The warning render path (parser + yellow tint/dot) exists and works, just unfed.
- **Project-wide scan via `--editor --quit`** is **unreliable**: it does NOT report parse errors
  for loose `.gd` files not attached to a scene (exits 0, clean stderr). Reliable project-wide
  would need one `--check-only` per file (N subprocesses) — deferred as an on-demand batch.

**DONE (2026-06-16) — quick-fix (the "yellow auto-fix").** `Ctrl+.` (`ShortcutActions.QUICK_FIX`,
rebindable) applies a safe auto-fix to the caret line if one exists. `features/quick_fix.gd`
(PURE): the string-key fix `d["k"]` → `d[&"k"]` — matches are found on the **masked** line
(`GdCodeMask.code_only`, shared with `GdLinter`) so a `["x"]` inside a string/comment is never
touched, then `&` is inserted at the same offset in the real line (right-to-left for multiple
keys). `CodeEditorView.apply_quick_fix` rewrites the line + emits `text_edited` so the warning
re-lints away. Verified: 9 unit cases (multi-key, already-StringName, array-literal, string/comment
interiors untouched) + a view integration (rewrite + edit reported + no residual fix). Add fixes by
extending `QuickFix` (kept parallel to the `GdLinter` rules).

**DONE (2026-06-16) — "No Hardcoded Strings" lint + fix extended to engine name APIs, with SIGNALS
handled specially.** Two distinct method groups (each a shared const in `GdLinter`, reused by the
fixers so lint+fix can't drift):
- **`SIGNAL_METHODS`** (`connect`/`disconnect`/`is_connected`/`emit_signal`): signals must be
  referenced **directly** — `pressed.connect(on_pressed)` / `pressed.emit()` — **never by name, not
  even as a StringName**. So the lint flags BOTH `connect("x", …)` AND `connect(&"x", …)` (regex
  `\(\s*&?["']`), message "reference the signal directly". `Ctrl+.` rewrites to the direct form via
  `features/signal_call_fix.gd` (PURE): finds the call (lookbehind so a complex receiver like
  `get_node("x").connect(` is rejected), balances parens/strings to extract the signal name + the
  rest of the args, and emits `[recv.]signal.method(rest)` (`emit_signal`→`.emit`). Conservative:
  bails (returns "" — lint still flags) on a complex receiver or a dynamic/non-identifier name.
- **`NAME_METHODS`** (groups `add_to_group`/…, input `is_action_*`/`get_action_*`, theme
  `add_theme_*_override`/`get_theme_*`, meta `set_meta`/…): these genuinely take a StringName name,
  so `&"…"` IS the fix — lint flags only the plain string form, `Ctrl+.` inserts `&`.
`QuickFix.fix_line` tries the signal rewrite first, else inserts `&` for keys + name-args. `\b`
avoids matching inside a longer ident (`reconnect("x")` not flagged). Verified: lint split (signals
get the direct message not StringName; name methods get StringName; already-direct/already-`&` clean)
+ fixes (`connect("p",cb)`→`p.connect(cb)`, `emit_signal("hit",a,b)`→`hit.emit(a,b)`, receiver +
CONNECT flags preserved, Callable arg preserved; complex-receiver/dynamic-name bail; name + key fixes
still work). GOTCHA: a helper returning untyped `Array` makes `arr[i]` a Variant → `:=` on an
expression using it fails to infer; return a typed `PackedStringArray`.

### DONE (2026-06-16) — diagnostics/traits backlog batch (4 features)
The Phase-5 "Still future" follow-ups, all SRP-decoupled (pure helpers + existing render pipeline:
`DiagnosticsController` → `_on_file_diagnostics` → view tint/gutter/hover + `ProblemsPanel`).

**More lint rules + fixes** (`GdLinter`, `QuickFix`):
- **Untyped declaration** rule — `var|const NAME = expr` with no `: Type` and not `:=` (regex
  `\b(?:var|const)\s+\w+\s*=(?!=)`; a `:` breaks `\w+\s*=`, `(?!=)` excludes `==`). Self-heals when
  auto-type-by-value is on; safety net when it's off/can't infer.
- **Value-returning func without `-> Type`** — multi-line `_lint_return_types`: a `func …():` header
  with no `->` (the `\)\s*:` only matches when the return type is absent) whose body has a
  `return <expr>`. Skips nested **lambda** bodies (`_skip_block`) so their returns don't count
  against the host. Higher false-positive surface; tightly regexed + unit-tested.
- **Pure `=`→`:=` fix** — `QuickFix.to_inferred_assign` (insert one `:` before `=`, offset taken from
  the masked line so a string/comment `=` can't trigger). `fix_line` split into granular
  `signal_fix`/`stringname_fix` so the menu can label them separately.

**Quick-fix MENU** (`Ctrl+.`): `_apply_quick_fix` now collects every applicable option — signal→direct,
string→StringName, untyped→`:=` (pure), untyped→explicit-type (engine `rewrite_untyped_declaration`),
and match-case fill — into `Array[QuickFixOption]` (`features/quick_fix_option.gd`: label + apply
Callable). 0 → no-op, 1 → applies directly (old feel), ≥2 → `ui/quick_fix_menu.gd` (PopupMenu) at the
caret. So an untyped decl offers both `:=` and an explicit type.

**Project-wide batch scan** (`Ctrl+Shift+B`, `ShortcutActions.SCAN_PROJECT`, rebindable):
`features/project_diagnostics_runner.gd` (Node) — instant in-process **lint pass** over every project
`.gd` (live buffer/disk, `DiagnosticsController.lint_now` = synchronous store, bypasses the
single-slot debounce) then a queued **compile pass** (one `--check-only` per file through the shared
single-file `GdScriptChecker`, advancing on each `checked`; emits `progress`/`finished`, `start()`
re-issue cancels). Skips the compile pass (lint-only) when `editor/diagnostics` is off so the queue
can't stall. `StatusBar.set_scan_progress` shows "Scanning N/M…"; the Problems panel fills as results
arrive and opens on finish (even when clean). Compile pass reads **disk** (unsaved buffers not
reflected); lint pass uses live buffers.

**Traits collision check** (`features/trait_collision.gd`, pure): a mirror member whose name also
appears in the host's own (non-trait) members or an earlier mirror → WARNING on that line ("Member
'X' from trait 'Y' collides…"). Third merged source `_trait` in `DiagnosticsController`, run in the
same debounced pass as the linter, gated by `editor/traits_enabled` (reused; `clear_traits()` on
toggle-off). New `DocumentScanner.member_at_line` maps a decl line → member name. The compiler still
flags the same as red on save; this is the as-you-type, trait-aware yellow. Limit: a trait *defined*
in the same file isn't counted as a host-own member (def blocks skipped).

**Verified:** unit (`GdLinter` untyped/return-type incl. lambda-skip + `QuickFix` granular/`:=` +
`TraitCollision` host/mirror/mirror-vs-mirror) + e2e through the real shell (Ctrl+. yields 2 options
on an untyped decl and applying `:=` rewrites the line; Ctrl+Shift+B scan over temp files surfaces
both a lint warning and a compiler error; trait collision lands a warning through the debounced pass).
GOTCHA confirmed: the debounce holds **one** pending file — fine in real use (only the active file
fires request_lint), but a test that keeps the shell alive while poking the controller can have a
restored file overwrite the slot; verify trait/lint pipelines on a standalone `DiagnosticsController`.

**Still future:** the Traits **conformance** check (Option B — a trait calling required host members),
collision handling for a same-file trait definition, a quick-fix for the new untyped/return-type
warnings beyond the menu's two untyped options, and orphan/rename handling of dangling mirrors.

## DONE (2026-06-16) — Overlay documentation panel (Alt+Home / Esc)
A help panel listing every IDE feature with a short example, dockable so it can sit alongside open
tabs. SRP split (pure data → presentation → shell placement):
- `ui/doc_entry.gd` (`DocEntry`, pure data: section/title/description/example) +
  `ui/docs_catalog.gd` (`DocsCatalog.entries()` — the content, grouped by section; **add a feature
  here and it shows up, no UI change**). Sections: autocomplete, match-on-enum, quick fixes,
  diagnostics, navigation, traits, typing helpers, editor.
- `ui/docs_overlay.gd` (`DocsOverlay`, PanelContainer): header (title + dock buttons
  **Overlay / Dock → / Dock ↓** + ✕) over a `ScrollContainer` of catalog entries (section headers,
  gold titles, wrapped descriptions, green code-box examples). Presentation only — emits
  `dock_requested(Dock)` / `close_requested`; `enum Dock { OVERLAY, RIGHT, DOWN }`.
- **Shell placement** without restructuring the scene: `_editor_host` is now wrapped in a `_dock_host`
  Control that also holds `_docs_overlay` (added after the host → drawn on top in overlay mode).
  `_apply_docs_layout()` sets the two children's anchors per mode via `_set_anchors` (anchors **and**
  zero offsets — the blank-control gotcha): hidden → editor full; OVERLAY → docs covers the editor;
  RIGHT/DOWN → editor shrinks to `_DOCS_DOCK_RATIO` (0.5) and docs takes the freed side. Views still
  add to `_editor_host`. Tabs + file tree stay visible (so the dock-alongside modes are coherent);
  "over the tabs" = over the editor working area, not the tab strip.
- **Input:** `ShortcutActions.TOGGLE_DOCS` (Alt+Home, rebindable) → `_toggle_docs`; **Esc** is a fixed
  (non-rebindable) hide handled early in `_shortcut_input` when the panel is visible.
- Verified e2e (real Alt+Home/Esc via `push_input`): starts hidden, Alt+Home shows + lays out
  (1048×714, non-zero), Dock →/↓ split 50/50, Overlay restores full rect, Esc hides + restores the
  editor; snapshot confirmed the rendered panel. Parse-check clean; throwaways removed.

## DONE (2026-06-16) — UI/UX & editor-customization batch (9 TODO features; multi-panel deferred)
A 3-phase batch of TODO.md UX items. Multi-panel split view stays deferred (its own plan); the
filesystem autoresize-on-scrollbar-midclick is deferred (lower priority).

**Phase A — cleanups.** Removed the status-bar "Autocomplete" label (`StatusBar`). Tabs: no X button
(`tab_close_display_policy = CLOSE_BUTTON_SHOW_NEVER`, middle-click still closes); `.gd` hidden via new
`EditorDocument.display_name()` (basename) in tab titles + `ProjectFileTree` leaf text (metadata keeps
the real path). Problems panel **auto-hides** when it was auto-opened and all diagnostics clear
(`EditorShell._problems_auto`; a manual Ctrl+Shift+M / scan open opts out).

**Phase B — tabs & filesystem.**
- **Tab RMB menu** (`ui/tab_context_menu.gd`): Pin/Unpin + Close / Close Others / Close to the Right /
  Close All. Pin = `TabStrip._pinned` (📌 marker, excluded from bulk-close). `TabStrip` exposes
  `is_pinned`/`set_pinned`/`ordered_paths`/`paths_to_right`; the shell drives closes via `DocumentStore`.
- **Ribbon** moved into a left VBox above the file tree, icon-only glyph buttons (📁 Open Folder / 💾 Save
  / ⚙ Settings); **Open File button dropped** (Ctrl+O still works). Frees the strip over the tabs.
- **File tree rainbow**: `ProjectFileTree._DEPTH_COLORS` per-depth `set_custom_color` (+ `v_separation`).
- **Explorer tools** (`ProjectFileTree`): drag-drop move (`_get_drag_data`/`_can_drop_data`/`_drop_data`
  → `file_move_requested`) and an RMB file menu (`ui/file_context_menu.gd`) Open/Rename/Delete/New File.
  Rename/New use `ui/file_name_dialog.gd`. The shell does disk ops (`DirAccess.rename_absolute`/
  `remove_absolute`, `FileAccess`) + keeps an open tab in sync (persist if dirty → close → reopen at the
  new path) + `_reindex_project()` (engine `set_project` + trait `build` + tree refresh). **RMB on a file
  is now the context menu** (was FOCUS_OR_OPEN; open stays on left=preview / double / middle=new tab).

**Phase C — editor intelligence & colours.**
- **New-line sugar** (`features/new_line_sugar.gd`, pure + `CodeEditorView._expand_new_line_sugar` first
  in `_apply_typing_fixes`): on a line whose only content is the prefix (indent allowed, caret at end), a
  curated table expands `v→var `, `co→const `, `cl→class `, `f→func ():` (caret before `(`), … Gated by
  `editor/newline_sugar` (default on). Trade-off: single-letter triggers win over identifiers starting the
  same on a fresh line — intended per the chosen "auto-expand on unique match".
- **Syntax-colour customization** (the "full picker + persistence"): `core/syntax_color_store.gd` (static,
  Settings section `syntax_colors`, hex values; ids `type:NAME`/`name:NAME` + `cat:numeric`/`cat:user_class`/
  `cat:trait`) → `theme/syntax_colors.gd` resolver (per-name → category → `ThemeProvider` default). The
  highlighter factory now asks `SyntaxColors` for type/class/enum/trait colours (added a `trait_names`
  param; the shell bundles them in `_make_highlighter`). `ui/editor_context_menu.gd` (RMB, built from
  `CompletionEngine.classify_token` → builtin/numeric/user-class/enum/trait) offers nav + "Set colour: …"
  (specific + category + reset) → `ui/color_picker_dialog.gd` → store + `_rebuild_highlighters()`.
- **Enum ⇄ strenum convert** (`features/enum_strenum_convert.gd`, pure): `to_strenum`/`to_enum`; menu
  offers it on an `enum` token / a `strenum` line. Limit: a `strenum` ultimately expands to a standalone
  `class_name` holder, so converting an enum nested in a class yields sugar that only fully makes sense at
  file scope (documented in the helper).
- **Verified**: unit (`NewLineSugar` table+caret, `EnumStrenumConvert` round-trip, `classify_token`
  categories) + e2e through the real shell (file create/rename/move/delete with tab-follow + pin survives
  Close All; a colour override recolours `int` then resets; typing `f` on an empty line → `func ():`;
  enum→strenum rewrite). Snapshots confirmed the ribbon + rainbow tree + 📌 pin. Parse-checks clean;
  throwaways removed.
- **GOTCHA**: `RMB` is handled in `CodeEditorView._gui_input` (mouse branch added before the key branch);
  `context_menu_enabled = false` disables CodeEdit's built-in cut/copy/paste menu in favour of ours.
  Pass `Array[String]` (not `PackedStringArray`) when a helper appends to a labels list by reference —
  packed arrays are copy-on-write and the appends may not propagate to the caller.

### DONE (2026-06-17) — deferred extras: file-panel autosize + bulk colour categories
- **Autosize the file panel** (`ProjectFileTree`): mid-click the vertical scrollbar → `autosize_requested(width)`;
  `_content_width()` measures the widest *visible* row (collapsed groups excluded, indentation included).
  The shell sets `_main_split.split_offset` (clamped 140–600). The Tree's VScrollBar has no public getter,
  so it's found among internal children (`get_children(true)` → first `VScrollBar`).
- **Bulk colour categories**: `SyntaxColorStore` gained `CAT_KEYWORD/MEMBER/NUMBER/FUNCTION` (+ existing
  `CAT_NUMERIC/USER_CLASS/TRAIT/STRENUM`) and `clear_all()` (via new `Settings.erase_section`). `SyntaxColors`
  gained `keyword/member/number/function/strenum_color()`; the highlighter factory now resolves its global
  colours (number/function/member/keyword, enum-value, const) and a new **`strenum_names`** param through
  them. Strenum holders are detected by the expander's signature — `DocumentScanner.is_string_enum_holder`
  (`const all: Array[StringName] = …`) → `ProjectClassIndex._strenum` → `CompletionEngine.strenum_class_names`
  → shell `_make_highlighter` (added *after* project classes so the strenum colour wins). The editor RMB menu
  now has an **"Editor colours" submenu** (`EditorContextMenu._build_bulk_submenu`) with all bulk categories +
  "Reset all custom colours" → shell `_on_bulk_color` (empty id = `clear_all`).
- Verified e2e: autosize width measured + split offset follows; a strenum holder is detected and recoloured
  via the bulk category; "all keywords" recolours `func`; reset-all restores every default. Parse-check clean.

## DONE (2026-06-17) — Multi-panel split editor groups (VSCode-style)
Reworked the single-editor model into **arbitrary N nestable split groups**; **one document lives in
exactly one group** (move semantics — no duplicate-open, no two-view sync). Built in 4 de-risking phases.
- **`ui/editor_group.gd`** (`EditorGroup`, VBox leaf): owns its own `DocumentStore` + `TabStrip` +
  editor-host + `views`/`active_view`/`preview_path`. Also the **drop target** for a dragged tab
  (`_can_drop_data`/`_drop_data` → `tab_dropped(group, path, Edge)`; `_edge_at` = outer-quarter bands).
- **`features/editor_group_tree.gd`** (`EditorGroupTree`): a binary tree of nested H/V `SplitContainer`s
  with `EditorGroup` leaves inside one `holder()` Control. `split(group, use_hsplit, after)` /
  `remove(group)` (collapse → promote sibling) / `group_of(path)` / `group_count`. Emits `group_created`.
- **Shell = coordinator.** The big win: `_active_group.active_view` IS the focused view, so the ~118
  feature references (find/diagnostics/quick-fix/completion/rename/colour) were **mechanically rerouted**
  (MP1, behaviour-neutral) and didn't each need rethinking. Lifecycle handlers are per-group
  (`_register_group` binds each group's store/tab signals); focus routes `_active_group` via
  `view.focus_entered` + tab activation. Cross-group helpers `_doc_anywhere`/`_view_anywhere`/`_focus_path`/
  `_all_views`/`_tree.group_of` replace the old single-`_views` lookups (open-anywhere → focus there;
  autosave/highlighter-rebuild/tab-size/session iterate all groups).
- **Triggers:** middle-click a tree file → `ProjectFileTree.Mode.SPLIT` → `_open_in_other_group` (splits
  side-by-side on first use). Drag a tab (`TabStrip._get_drag_data` → `{tab_path}`; native rearrange
  disabled) onto a group → `_on_tab_dropped`: edge → `_tree.split` + `_move_doc`; centre → `_move_doc`.
  `_move_doc` adopts the **same `EditorDocument` object** (`DocumentStore.adopt`) so text + dirty + caret
  survive the move.
- **Session (MP4):** `SessionStore` now persists a **layout tree** (LK_* keys: leaf {files,active} / split
  {h,offset,children[2]}) via `_capture_layout`/`_restore_layout`; back-compat — a legacy flat session (or
  none) restores into the single root group.
- **GOTCHA:** the docs overlay / dock-host must anchor `_tree.holder()` (the dock-host child), **not** the
  active group — anchoring the group left the holder unsized → 0-height blank editors after a collapse.
  `_apply_docs_layout` anchors the holder.
- **Verified per phase** (headless + e2e): MP1 parity (open/close/pin/save/diag/find/docs) matched the old
  single-group behaviour; MP2 split/move(caret-preserving)/collapse/`group_of` + side-by-side render;
  MP3 edge-drop split + centre-move + mid-click-other-panel (both groups render, snapshot of two panes);
  MP4 a saved split restored by a fresh shell into two groups. Parse-checks clean; throwaways removed.
- **Known limits / next:** within-strip tab **reorder** by drag was dropped (custom drag replaced native
  rearrange); a visible drop-zone highlight during a drag isn't drawn yet (the edge logic is positional).

### DONE (2026-06-17) — drag-and-drop a tab into another/new panel (the real bug behind "capped at 2")
**The feature was wired but never fired in the running app.** Godot's drop search climbs the Control
parent chain from the topmost hit control but **stops at the first control whose `mouse_filter == STOP`**
(confirmed by source + a probe: `CodeEdit`, `TabBar`, and a plain `Control` all default to `STOP`; only
`Container`-derived nodes like `VBoxContainer` default to `PASS`). The `EditorGroup` (a VBoxContainer)
had the only `_can_drop_data`/`_drop_data`, but the `CodeEdit` filling its editor area (and the `TabBar`)
sat on top with `STOP`, so the search was swallowed there and **never reached the group** — dropping a tab
did nothing, and the only way to make a 2nd panel was middle-click, which felt like a 2-panel cap.
- **Fix (SRP, signals not direct calls):** `CodeEditorView` and `TabStrip` now implement their **own**
  `_can_drop_data`/`_drop_data` (they ARE the STOP control the search hits) and forward the drop up as a
  global position via signals — `CodeEditorView.drop_received` → shell `_on_view_drop_received` →
  `EditorGroup.accept_drop(global_pos, path)` (maps global→group-local, resolves the edge-quarter, emits
  `tab_dropped`); `TabStrip.drop_forwarded` → `EditorGroup._on_tab_strip_drop` (always `Edge.CENTER` —
  dropping on a tab row = move in, never split). `editor_host.mouse_filter = IGNORE` so a drop over an
  empty host (no active view) bubbles to the group's own overrides. Edge→split in the shell:
  LEFT/RIGHT → HSplit (side-by-side), TOP/BOTTOM → VSplit (stacked), RIGHT/BOTTOM = new group after.
- **Verified** through Godot's REAL input pipeline (`Viewport.push_input`): a genuine press→motion→release
  drag now reaches `_get_drag_data` → `_can_drop_data` → `_drop_data` → `accept_drop` → split (the exact
  path that used to be swallowed), plus a direct-`accept_drop` test for the edge→orientation math
  (RIGHT→HSplit, BOTTOM→VSplit, CENTER→move) and middle-click→other-panel. N>2 confirmed (2→3→4 groups).
- **GOTCHA (drag/drop e2e):** (1) `InputEventMouseMotion.relative` MUST be set on each simulated motion —
  drag detection accumulates `relative` against a threshold; absolute position alone never starts a drag,
  so `_get_drag_data` never fires. (2) Headless defaults to a **64×64 viewport** → set
  `get_window().size` to a real size or drop targets land off-screen. (3) The drop **position** is
  unreliable headless: the DummyDisplayServer pins the live mouse to `(0,0)`, so a simulated drop always
  lands at the origin regardless of the release event — verify *which* edge/target via a direct
  `accept_drop(global_pos, …)` call (deterministic, real production path), not via the simulated drop's
  landing point. (4) Moving a doc out can empty its source group → auto-collapse → the group is freed;
  don't hold a reference to a group across a move that might empty it.

## DONE (2026-06-18) — fix: small modal dialogs not closing on Escape
**Bug:** `RenameDialog`, `FileNameDialog`, `SettingsPanel`, `ColorPickerDialog` (all `extends Window`)
did not close on Escape. **Root cause (confirmed via headless probe):** unlike `AcceptDialog`
(`FileDialog`/`ConfirmationDialog`, used for Open File/Folder/Delete) and `PopupMenu` (the RMB/quick-fix
menus), which both close on Escape natively, a plain `Window` has **no built-in Escape handling** —
`close_requested` only fires on the OS close button, not Esc.
**Fix:** new `ui/popup_window.gd` (`PopupWindow extends Window`) overrides `_input` to hide itself on
Escape (only effective while `visible`, so it's a no-op for any other focused window); the four dialogs
now `extends PopupWindow` instead of `extends Window`. Verified headless: each dialog opened alone closes
on a real `push_input(KEY_ESCAPE)`. (A contrived test stacking two of these dialogs at once showed the
backgrounded one doesn't regain focus to receive its own Escape — not a real scenario here, since none of
these dialogs are opened from within another, but worth knowing if a future dialog nests one inside another.)

## DONE (2026-06-19) — type-hint completion after `:` (3 fixes)
**Goal:** after `var x:` / `const x:` / param `(x:`, offer only types (Godot classes, project
`class_name`s, current-doc enums) — never locals/keywords/strings.

1. **Enum types missing.** `CompletionEngine._type_completions` now takes `text` and prepends the
   current document's enums (`DocumentScanner.enum_values` keys) as `ENUM` items at `LOC_LOCAL`,
   alongside the existing project classes + builtins + engine classes. Cross-class enums
   (`var x: GE.DIRECTION`) already work via chain completion once `GE.` is typed.
2. **Typing `:` never re-queried the engine.** `CodeEditorView._maybe_autocomplete` only triggered on
   `.`, `=`, or word chars, so the stale name-completion popup lingered past the colon. Added
   `_re_type_hint_colon` (matches `var/const NAME:` and `(NAME:` / `, NAME:`, but NOT `if:`/`for:`/
   `while:`/`else:`/`match:`/`func():`/slice `[a:`) → re-request on `:`. Also added
   `_re_var_name_typing` to suppress completion while naming a new var/const (mirrors the existing
   func-name suppression) so the file's own symbols don't pop up mid-name.
3. **Root cause of the "useless quoted strings": no comment delimiter on CodeEdit.** Completions
   appeared **wrapped in quotes** (`"Attribute"`) and the popup showed string-enum const values.
   Confirmed via headless bisection: CodeEdit's built-in `is_in_string` returned `0` (in-string) at a
   plain `var x:` line because quotes/apostrophes **inside `#` comments** (e.g. `that's`, a `&"..."` in
   a docstring) were parsed as real string delimiters — CodeEdit didn't know `#` starts a comment, so
   every line below was mistaken for being inside a string, and CodeEdit auto-quotes all completion
   options when `is_in_string >= 0`. **Fix:** `_configure` now calls `add_comment_delimiter("#", "")`
   (guarded by `has_comment_delimiter`). With it, `is_in_string` at the `var x:` line is `-1` and options
   render unquoted. (CodeEdit's default string delimiters `'`/`"` were already present; only the comment
   delimiter was missing — the highlighter colours comments but does NOT feed CodeEdit's region tracking.)

## DONE (2026-06-19) — diagnostics validate on "settle", not mid-typing
**Bug:** the Problems panel populated *while typing* — e.g. `var asdas:` flashed a red
`Expected indented block for property after ":"` parse error before the line was finished.
**Root cause:** the compiler check (`DiagnosticsController.check` → `--check-only` subprocess) was
fired from `EditorShell._persist`, and auto-save persists on a short debounce — so a half-typed line
got saved and checked mid-edit. (Lint warnings were likewise debounced as-you-type.)
**Fix (shell-side timing only; the checker/linter are unchanged):**
- New `_unvalidated: Dictionary[String, bool]` — `_on_view_edited` just marks the path dirty (it no
  longer lints live); `_persist` no longer checks (comment added explaining why).
- New `_validate_doc(doc)` = persist-if-modified (so the disk-reading subprocess sees latest text) +
  `check` + `request_lint`, clearing the dirty flag.
- New `_on_view_line_left(view, _line)` (connected to `CodeEditorView.line_left`, which fires on caret
  line-change AND `focus_exited`) calls `_validate_doc` when the doc is dirty. Connected **after**
  `_auto_type.on_line_left` so validation sees the line's final (possibly auto-typed) text.
- Explicit save (`_save_active`) and tab activation (`_on_active_changed`, unchanged) also validate.
- `_on_document_closed` erases the dirty flag.
`GdScriptChecker` already coalesces (one worker + one pending), so rapid line navigation can't spawn a
backlog of subprocesses; and `_validate_doc` only runs when the doc was actually edited, so pure
navigation doesn't re-check. Verified: headless parse check clean.

## DONE (2026-06-19) — autocomplete popup colours match the editor's per-token colours
**Issue:** the type-hint completion list rendered **every** option in the same type-blue, so the popup
didn't match the code. The visible tell: a `var x:` list of `_WorkTool`, `StringName`, `AcceptDialog`, …
was uniformly blue, even though in the editor the **engine ClassDB classes** (`AcceptDialog`, `AESContext`,
…) are drawn in the default grey text — only project classes and built-in types are blue.
**Root cause:** `CompletionItemMapper._color` keyed off `CompletionItem.Kind` and returned `ThemeProvider.TYPE`
(blue) for **all** CLASS items, bypassing the `SyntaxColors` resolver and ignoring the fact that the editor
highlighter colours only a *subset* of class-like tokens (the ones in its keyword lists).
**Fix — copy the editor, don't re-derive (mapper-side only; resolver/store unchanged):** the winning
approach is NOT to re-bucket items by Kind (that drifts from what the editor actually draws). `apply` now
grabs the view's live `edit.syntax_highlighter as CodeHighlighter` and `_color(item, highlighter)`:
- **If `highlighter.has_keyword_color(item.text)` → use `get_keyword_color(item.text)` verbatim.** That
  single line covers every *named* token the editor colours — project classes, traits, strenum holders,
  built-in types, doc enums, keywords — so the popup can't diverge from the code, and any user "Set colour"
  override is honoured for free (the highlighter is built from `SyntaxColors`). Project classes → blue (or
  the override); built-in types → blue.
- Only kinds the editor colours by a GLOBAL rule rather than a per-keyword entry fall through to that global:
  FUNCTION→`function_color`, MEMBER/VARIABLE→`member_color`, CONSTANT→`number_color`, KEYWORD→`keyword_color`.
- Everything the editor leaves uncoloured — **engine ClassDB classes** (`Node`, `AcceptDialog`, `Area2D`, …),
  which are in no highlighter list — falls to `ThemeProvider.FG` (default text). **This is the visible payoff:**
  engine classes are grey in the popup just like in the code, while the user's own classes + built-ins stay
  blue. (Earlier attempts that returned type-blue for all CLASS items looked identical to the original bug.)
- `CompletionItem.DETAIL_TRAIT` const was still added (replacing the hardcoded `"trait"` literal in
  `trait_controller.offer_imports`), though the keyword-colour path now handles traits directly.

**Confirmed working in the real app** (after the earlier dead-ends): could not screenshot headless (no GPU
in sandbox; DummyDisplay doesn't render popups, non-headless hangs on d3d12 — `--rendering-driver opengl3`
boots but the main loop stalls without a composited window). Verified instead via a temporary `[color]` line
in `_intel_debug.log` + the user's screenshots: `highlighter=present`, project classes `#56a8f5`, engine
classes render grey. The diagnostic line was removed after confirmation.

**Note:** custom colours are set via the editor **right-click → "Set colour: …"** menu (`SyntaxColorStore` →
`settings.cfg [syntax_colors]`); there is no colour tab in `SettingsPanel`.

## DONE (2026-06-19) — split enum/built-in-type colours + example-driven "Editor colours" submenu
**Issue:** the colour system collapsed distinct token kinds. Enum names shared the **user-class** colour
(`gdscript_highlighter_factory._color_document_symbols` coloured them via `SyntaxColors.user_class_color`),
so an enum could never differ from a class. Non-numeric built-in types (`String`, `Vector2`, `Array`, …)
had no group bucket — only per-name overrides. And the "Editor colours" submenu labels were abstract
("All keywords", "All numerics") with no hint of which tokens each applies to.

**Change (resolution mechanism unchanged — per-name → category → ThemeProvider default — just extended):**
- **New categories** in `SyntaxColorStore`: `CAT_ENUM := &"cat:enum"` and
  `CAT_BUILTIN_TYPE := &"cat:builtin_type"`.
- **Resolvers** (`SyntaxColors`): new `enum_color(name)` (per-name → `CAT_ENUM` → `TYPE`); `type_color`
  gains a `CAT_BUILTIN_TYPE` layer **below** `CAT_NUMERIC` (so order is per-type → numeric (int/float only)
  → built-in-type → `TYPE`). `user_class_color` no longer documents enums (enums moved off it).
- **Highlighter**: `gdscript_highlighter_factory` line 65 now calls `enum_color(enum_name)`; the `_TYPES`
  loop already routes through `type_color`, so the built-in-type layer applies with no further edit.
- **New `core/syntax_color_catalog.gd`** (`class_name SyntaxColorCatalog`) — single source of truth for the
  bulk targets as **typed parallel arrays** (`ids()→Array[StringName]`, `labels()`/`examples()`→
  `PackedStringArray`) + `describe(id)→"Label — examples"`. Ids built via `SyntaxColorStore` consts /
  `type_id()` (no hardcoded `cat:`/`type:` strings). Order: Keywords, Members, Numbers, Methods, Classes,
  Enums, Built-in types, Numerics, **int type**, **float type**, Traits, String enums.
- **`EditorContextMenu._build_bulk_submenu`** now iterates the catalog and renders `"Label — examples"`
  (e.g. `Keywords — if, for, var…`) instead of the old hardcoded `entries` array. Dispatch (`_on_bulk_id` →
  `bulk_chosen` → shell `_open_color_dialog`) is unchanged and already accepts the `type:int`/`type:float`
  ids, so int and float are now individually colourable from the menu (vs. only the lumped "Numerics").
- **`editor_shell`**: `_append_color_actions` gives `ENUM` its missing bulk option ("Set colour: all enums"
  / `CAT_ENUM`) and `BUILTIN_TYPE` one too ("Set colour: all built-in types" / `CAT_BUILTIN_TYPE`);
  `NUMERIC_TYPE` stays on "all numerics". `_open_color_dialog` now prompts with a friendly
  `_color_target_label(id)` — catalog `describe()` for bulk targets, else a prefix-stripped
  `type 'Vector2'` / `'MyClass'` — instead of the raw `cat:keyword`/`name:…` id.
- **Cascading reset**: the right-click "Reset colour" used to clear the per-name **and** category
  override together (straight to default). It now steps down the cascade one level per reset — drops the
  per-name override first (revealing the category colour, label "Reset colour"), and only once just the
  category override remains does it clear that (label "Reset category colour" → default). The bulk
  submenu's "Reset all custom colours" (`clear_all()`) is unchanged.

**Defaults unchanged:** enums & built-in types still default to `ThemeProvider.TYPE`; nothing looks
different until the user sets a colour — this only adds the *ability* to differentiate. (A distinct default
enum colour would mean adding a `ThemeProvider.ENUM` const — left out intentionally.)

**Validated:** headless `--editor --quit` clean on stderr (also refreshes the class cache for the new
`SyntaxColorCatalog` `class_name`).

## DONE (2026-06-19) — fix: colour-picker dialog grew past the screen, hiding Apply/Cancel
**Issue:** opening the "Set colour" picker sometimes rendered a dialog taller than the app window — the
`ColorPicker` filled everything and the Apply/Cancel row was pushed off the bottom edge (unreachable).
**Root cause:** `ColorPickerDialog` (a `PopupWindow`/`Window`) had `wrap_controls = true`, which sizes the
window to its content's *combined minimum size*. A `ColorPicker`'s min height (picker square + sliders +
hex + the Swatches/Recent-Colors foldables) exceeds the requested `popup_centered(340×480)`, so the window
grew taller than the app and the buttons (last in the VBox) ended up below the visible area.
**Fix** (`ui/color_picker_dialog.gd`, presentation only):
- `wrap_controls = false` — the window keeps the explicit size we give it instead of growing to content.
- The `ColorPicker` now lives in a `ScrollContainer` (`SIZE_EXPAND_FILL`, horizontal scroll disabled), so
  if the picker is taller than the dialog it **scrolls** while the buttons row stays pinned and visible.
- `open()` clamps the popup size to the app window (`get_tree().root.size - 24`) so it can never spill past
  the bottom edge; `min_size` lowered to 320×300 so small windows still fit.
**Gotcha recorded** in `CLAUDE.md` (CodeEdit/UI): don't `wrap_controls` a `Window` around a `ColorPicker`
(or any tall, variable-height control) — scroll the content and clamp the window instead.

---

## 2026-06-19 — Testing solution: GdUnit4 harness + pure-logic-core unit suite

Plan: `~/.claude/plans/read-selection-shimmying-acorn.md`. Addresses the `TODO.md`
"Proper testing solution" item. Before this there were **zero committed tests** — the
"unit/integration/e2e tests" referenced throughout this log were throwaway `--script`
files, so there was no regression net and no shared convention.

**Decisions (asked the user):** framework = **GdUnit4** (over GUT / a custom runner);
initial scope = **infra + the pure-logic core** (backfill controllers/UI later); rule
strictness = **affected + fast suite per change, full suite before "done"**.

**Install / wiring.**
- Vendored GdUnit4 **v6.1.3** (GDScript-only, no C# net folder) into `addons/gdUnit4/`;
  enabled via `[editor_plugins]` in `project.godot`. Requires Godot 4.5+ (we run 4.6.1).
  `plugin.gd` registers **no autoloads** (docks/context menus only) and self-skips when
  headless / `-a` is present, so CLI runs need nothing extra.
- `.gitignore`: added `/reports/` (GdUnit4's generated HTML/XML report dir).
- Ran `--editor --quit` once to register `GdUnitTestSuite` + the new `*_test.gd` in the
  global script class cache for headless discovery.

**Runner (`tests/run_tests.ps1`).** Two GdUnit4-on-Godot-4.6 gotchas hit and worked
around:
1. Bundled `runtest.cmd` passes `--remote-debug tcp://127.0.0.1:0`; Godot 4.6 **rejects
   port 0** ("must be between 1 and 65535"). The flag exists to stop the interactive
   `debug>` prompt from hanging on a parse error. Fix: invoke `GdUnitCmdTool.gd`
   directly with a valid but **closed** port (`tcp://127.0.0.1:6007` → refused → same
   no-hang effect).
2. GdUnit4 v6 **refuses headless by default** (exit 103, "Headless mode is not
   supported"). Our suites use no UI `InputEvent`s, so we pass `--ignoreHeadlessMode`.
   The wrapper sets `GODOT_BIN`, forces `--headless`, returns GdUnit4's exit codes
   (0 pass / 100 fail / 101 warn).

**Convention (unified, documented in `CLAUDE.md`).** `tests/unit/<source>_test.gd`
`extends GdUnitTestSuite`; `test_<behavior>()` methods; fluent asserts
(`assert_str/int/bool/array/dict/that`); pass `assert_array(x, false)` to skip strict
array-type checks when comparing a `Packed*`/typed array to a literal; disk-touching
tests inject a temp path and clean up in `after_test()`. `tests/e2e/` reserved.

**Coverage delivered — 14 suites, 60 test cases, all green.** Pure-logic core only:
- `intel/`: `completion_engine` (type-position/global completion, `symbol_at`,
  `classify_token`, `infer_type`, `rewrite_untyped_declaration` — chose ClassDB-member-
  independent assertions for stability), `document_scanner`, `trait_block_parser`,
  `string_enum_expander`, `completion_item`.
- `features/`: `gd_linter` (one input per rule), `spacing_formatter`, `text_search`,
  `diagnostic_parser`, `trait_sync`, `trait_mirror`, `match_fill`.
- `core/`: `session_store`.
- plus `smoke_test` (harness self-check).

**One production tweak:** `SessionStore._init(p_path := _PATH)` — an optional injected
path (member `_path` replaces the hardcoded const at the two ConfigFile call sites) so
tests round-trip via `user://gdunit_session_test.cfg` instead of clobbering the real
`user://session.cfg`. Backward-compatible (sole caller `editor_shell.gd:57` uses no
args); matches the project's existing DI-for-testability pattern.

**Deliberately deferred (backfill):** `CompletionItemMapper` (needs a live `CodeEdit`),
`EditorGroupTree` (Node pulling the `EditorGroup` UI scene), `TypeResolver`/project-index
classes, and all Node-controller + UI/CodeEdit `scene_runner` e2e — these are the path
to the user's "all features covered" goal, added incrementally under the new rule.

**The rule** is now in `CLAUDE.md` (Testing section + a standing decision): after any
change run the fast unit suite + affected tests, and the full suite before declaring a
feature done.

---

## 2026-06-19 (later) — Replaced GdUnit4 with an in-repo runner (supersedes above)

After living with GdUnit4 for the work above, dropped it for a hand-rolled runner. The
honest assessment: our suite is 100% pure in/out logic and used **none** of GdUnit4's
real value (scene_runner, mocking, doubling); against that we paid a large vendored
addon (counter to the no-deps ethos) and three Godot-4.6 fights (port-0 in `runtest.cmd`,
the headless guard needing `--ignoreHeadlessMode`, and a missing class cache → hard
exit-1 discovery failure). For a pure-logic suite a ~2-file runner is the better fit;
GdUnit4 only re-earns its place if the UI/e2e backfill outgrows a hand-rolled harness.

**New harness (`tests/framework/`, ~2 files, zero deps):**
- `test_case.gd` — base (`extends RefCounted`, **no class_name**). Flat asserts that
  record into `_failures` instead of aborting (GDScript has no try/catch):
  `assert_eq/ne` (deep-compares arrays — normalizes `Packed*`/typed arrays to a plain
  Array so they equal a literal), `assert_true/false`, `assert_lt/gt`,
  `assert_null/not_null`, `assert_contains`, `assert_has/has_all`, `assert_size`,
  `assert_empty/not_empty`. Lifecycle: `before/after/before_test/after_test`.
- `test_runner.gd` (`extends Node`) — recursively discovers `tests/**/*_test.gd`
  (skips `framework/`), `load()`s each, identifies suites via
  `is_instance_of(suite, preload(test_case))`, runs `test_*` methods (via
  `get_method_list()`), prints `PASS/FAIL` + a summary, `get_tree().quit(0|1)`. A filter
  substring comes from `OS.get_cmdline_user_args()`.
- `test_main.tscn` — trivial scene whose root runs `test_runner.gd`.

**Design choices that fix the GdUnit4 pain:**
- **Scene run, not `-s`** (`--headless --path . res://tests/test_main.tscn`): the project
  main loop initializes, so the `Settings` autoload is live (future controller/UI tests
  need it). `run_tests.ps1` rewritten accordingly; exit 0 pass / 1 fail; optional filter
  forwarded after `--`.
- **Extend-by-path + no class_name anywhere in the framework** → the runner itself needs
  no editor pass / global class cache (the exact thing that hard-failed GdUnit4 cold).
  Caveat: a test referencing a project `class_name` still needs the cache, like the app.
- Dynamic suite calls are unsafe-access by nature (reflection) — `@warning_ignore`d on the
  one runner function. Generic assert params are intentionally untyped (the one accepted
  exception to the no-Variant rule — every assert lib is generic).

**Migration:** all 14 suites (60 cases) ported — only the `extends` line + fluent→flat
assert calls changed; `before_test()`/`after_test()` overrides kept verbatim. Removed
`addons/gdUnit4/` (and the now-empty `addons/`), the `[editor_plugins]` line in
`project.godot`, the `reports/` dir, and the `/reports/` gitignore entry. SessionStore's
injected-path tweak stays (still the right call for temp-file testing).

**Verified:** full suite **60/60 green, exit 0**; `--editor --quit` clean on stderr after
removal; break-one → exit 1; cold-cache behavior understood (runner runs and reports;
project-class-referencing suites need the cache, same as the app).

---

## 2026-06-19 (later) — Coverage backfill toward "all features covered" (pure layer)

Expanded the suite from 14→**33 suites / 132 cases**, all green, in three waves of
**pure** (no Node/UI/Settings/subprocess) classes:
- **features/ helpers (9):** `gd_code_mask`, `new_line_sugar`, `enum_strenum_convert`,
  `stringname_const_expander`, `string_type_convert`, `stringname_literal_context`,
  `signal_call_fix`, `quick_fix` (+ `quick_fix_option`), `trait_collision`.
- **intel/ (6):** `variant_type_names`, `builtin_type_members`, `class_db_index`
  (ClassDB available headless — asserts on stable members like `Node2D.position`),
  `project_class_index` + `type_resolver` + `trait_index` (all driven via `update_file`
  / in-memory text, no disk scan).
- **core/theme pure data (4):** `shortcut_defaults`, `syntax_color_catalog`,
  `syntax_color_store` (only the pure `type_id`/`name_id` + `CAT_*` consts), `search_match`.

**Deliberately deferred (the remaining path to full coverage), with the blocker each
needs:**
- **Settings-backed stores** — `HiddenPathsStore`, `ShortcutRegistry` (override-init +
  `rebind`/`reset`), `SyntaxColorStore` (`has`/`color_of`/`set_color`/`clear`),
  `SyntaxColors` (resolver over the store). `Settings._store_value` persists to
  `user://settings.cfg` on every write and getters read mutable global state → tests
  would be non-deterministic and could clobber the user's config. **Recommended seam:**
  give the `Settings` autoload an injectable/overridable config path for tests (same
  pattern `SessionStore` got), then these become straightforward.
- **Node controllers** — `auto_save`/`auto_type`/`auto_format`/`completion`/`find`/
  `search`/`diagnostics`/`trait` controllers, `project_diagnostics_runner`: need Node
  lifecycle + timers/signals (and usually Settings). Integration tests via a scene.
- **Subprocess** — `gdscript_checker`, `project_diagnostics_runner`: spawn `OS.execute`
  (~0.2–1s each); slow integration tests.
- **File-IO scanners** — `project_files`, `project_search`: testable against a temp dir
  (medium effort).
- **UI / CodeEdit** — `code_editor_view`, `tab_strip`, `editor_group(_tree)`,
  `project_file_tree`, `status_bar`, panels/dialogs/menus, `completion_item_mapper`
  (needs a live `CodeEdit`), `gdscript_highlighter_factory`, and `editor_shell`: need
  scene-based e2e (mind the DummyDisplayServer caveats in `CLAUDE.md`).
- Trivial constant-only files (`shortcut_actions`, `settings_keys`, `gdscript_lexicon`,
  `debug_log`) intentionally skipped — no logic to test.

---

## 2026-06-19 (later) — Settings test-seam + Settings-backed store coverage (36 suites / 152 cases)

Built the deferred **Settings-isolation seam** and used it to cover the four Settings-backed
classes. All green.

- **Seam (`core/settings.gd`):** `const _CONFIG_PATH` → `const DEFAULT_CONFIG_PATH` +
  `var _config_path`; added `use_config_for_test(path)` which redirects persistence to `path`
  and reloads a fresh `ConfigFile` (clean slate). The autoload is a singleton the stores call
  statically, so the seam has to live on Settings itself (can't inject per-store). Mirrors the
  `SessionStore` injected-path pattern.
- **Shared base (`tests/framework/settings_test_case.gd`):** `before_test()` points Settings at
  a throwaway `user://gdide_settings_test.cfg` (so every test starts with **no overrides** →
  deterministic, and the real `user://settings.cfg` is never written); `after_test()` restores
  the live path (read-only) and deletes the temp file. Suites needing their own setup override
  `before_test()` and call `super.before_test()` first (e.g. ShortcutRegistry builds its
  instance after isolation so `_init` sees an empty config).
- **Covered (+3 suites, SyntaxColorStore expanded in place):** `hidden_paths_store` (hide/
  unhide/idempotence), `shortcut_registry` (defaults, `match_action`, `rebind`/`reset`,
  persistence across instances, the `binding_changed` signal via a self-captured member),
  `syntax_color_store` (now incl. `has`/`color_of`/`set_color`/`clear`/`clear_all`),
  `syntax_colors` (resolution order: per-name → category → ThemeProvider default).

**Remaining backfill:** Node controllers, subprocess (`gdscript_checker`/diagnostics runner),
file-IO scanners (`project_files`/`project_search`), and UI/CodeEdit e2e — all need
scene/Node/subprocess harnesses, not just Settings isolation.

---

## 2026-06-19 (later) — File-IO scanners + debounce controllers (40 suites / 164 cases)

Two new test harnesses + coverage of the disk scanners and the timing controllers. All green;
no leaked-object warnings (nodes freed in teardown).

- **`tests/framework/temp_dir_test_case.gd`** — builds a throwaway `user://gdide_scan_test/`
  tree (`a.gd`, `sub/b.gd`, `.hidden/c.gd`, `notes.txt`) before each test and recursively
  removes it after. Covers **`project_files`** (recursive `.gd` listing skips dot-dirs +
  non-`.gd`) and **`project_search`** (matches across files; empty query/root; **provider
  overrides disk** when a file is "open").
- **`tests/framework/node_test_case.gd`** (extends `settings_test_case`) — `_mount(node)` adds
  a Node under the scene root so its `_ready` runs, with auto-`free()` teardown. Covers the two
  debounce controllers **`auto_save_controller`** and **`auto_format_controller`**: the timer is
  (re)started only when the toggle is on, and its `timeout` emits `save_due`/`format_due`. The
  timer signal is fired directly (`ctrl._timer.timeout.emit()`) so tests don't wait out the
  real 0.6–1.5s debounce — and the runner has no async/await support anyway.

**Still deferred (UI-coupled — need a `CodeEditorView`/panel double or scene e2e):** the
`find`/`search`/`completion`/`auto_type` controllers (their pure cores — `TextSearch`,
`ProjectSearch`, `CompletionEngine` — are already covered), `diagnostics`/`trait` controllers,
the `gdscript_checker`/diagnostics-runner **subprocess** path, and all `ui/` + `editor_shell`
CodeEdit e2e.

---

## 2026-06-19 (later) — Comprehensive shortcut coverage + CodeEditorView e2e + runner hardening (41 suites / 173 cases)

Requested: guarantee the custom-feature **shortcuts** are covered; plus push into the e2e layer.

- **Shortcuts (registry-level, the robust guarantee)** — `shortcut_registry_test` now asserts
  **every** default in `ShortcutDefaults.ordered_actions()` round-trips (build the key event from
  its binding → `match_action` returns that action), that no two defaults share a combo, and that
  `ordered_actions` covers every binding. Combined with the existing rebind/reset/persist/signal
  tests, the shortcut system is comprehensively covered at the unit level. **Not covered:** the
  shell's key→feature dispatch glue (`_dispatch_shortcut`), because booting `EditorShell` is
  side-effecting (`DEFAULT_PROJECT_DIR` scan + real `SessionStore` read + session-autosave timer);
  that thin `match` stays a manual/full-e2e gap.
- **CodeEditorView e2e** (`code_editor_view_test`, via the new node-mount base) — a real `CodeEdit`
  mounted in the tree: `bind_document` sets text + registers the `#` comment delimiter (guards the
  documented is_in_string/quote-wrapping gotcha), `set_document_text`/`apply_quick_fix` sync the
  document + caret + emit `text_edited`, `apply_diagnostics`/`diagnostic_at_line` mark + clear, and
  the pure view helpers `_open_double_quote_start`/`_in_string_or_comment`. The as-you-type fixes
  fire on the **deferred** `text_changed` (no await in the runner), so their pure logic stays in the
  per-feature suites.

**Two runner bugs found & fixed (a real false-pass):**
1. `node_test_case._mount` added to the **Window root**, which is "busy setting up children" during
   the runner's `_ready` → `add_child` failed → controllers' `_ready` never ran → `_timer` null →
   `request()` hard-errored. Now mounts under the **runner node** (exposed via
   `Engine.set_meta(&"gdide_test_host")`). The earlier `auto_save`/`auto_format` suites were
   silently false-passing because of this.
2. **A GDScript runtime error inside a test isn't catchable** (no try/catch) — it aborts the method
   and the runner counted "no failures" as a pass. Added an **assertion counter** (every assert
   funnels through `_record`); the runner now **fails any test that ran zero assertions** (early
   abort or empty test). Verified with a throwaway probe (empty test + crash-before-assert → both
   reported FAIL). This is the best available guard given the language limitation.

---

## 2026-06-19 (later) — EditorGroupTree e2e; mapper/checker hit the async wall (42 suites / 179 cases)

- **`editor_group_tree`** — covered the split-layout binary tree on detached nodes (no live tree
  needed): `create_root`/`split`/nested split → `group_count`, `remove` collapse (and never below
  the last group), `group_of`/`has_path` lookup, and the `group_created` signal count. `EditorGroup`
  (VBoxContainer) + `TabStrip` (TabBar) instantiate fine headless.
- **`completion_item_mapper`** — attempted, then dropped: `get_code_completion_options()` only
  populates with an **active** popup (a real `request_code_completion` context), not bare
  `apply()` + `update_code_completion_options()`. A robust test needs a full completion-popup
  trigger → belongs with the completion e2e.
- **`gdscript_checker`** — not unit-testable as-is: it runs the compiler on a background `Thread`
  and emits `checked` via `call_deferred`, so the result can't be observed synchronously.

**The wall:** nearly everything left — the `gdscript_checker`/diagnostics-runner subprocess, the
completion popup + `completion_item_mapper`, the deferred as-you-type fixes, and the
find/search/completion/diagnostics/trait controllers — is **async or deferred-frame** based. The
runner is synchronous (no `await`). The gating next step for further coverage is to **add
await/frame support to the runner** (run a test method as a coroutine, await it, pump N idle
frames for deferred/threaded work), then these become reachable. Until then they're a documented
gap, with their pure cores already covered.

---

## 2026-06-19 (later) — Async runner + subprocess & completion-popup e2e (45 suites / 185 cases)

Built the async runner support flagged above, then used it to reach the previously-blocked async
layers. All green; clean stderr.

- **Async runner** — `_ready`/`_run_suite` are now coroutines; the per-test call is
  `@warning_ignore("redundant_await") await suite.call(method_name)` (waits for a coroutine test,
  harmless for sync ones). `test_case` gains `var tree: SceneTree` (injected) + `_await_frames(n)`
  (pump idle frames for deferred work) and `_await_until(predicate, timeout_ms)` (wall-clock pump
  for threaded/subprocess work). Confirmed the await is real with a **self-validating**
  `async_smoke_test`: it asserts a `call_deferred` ran only *after* `await _await_frames(1)` — if
  the runner didn't actually wait, zero assertions run before the check and the zero-assertion guard
  fails it. (So a broken await can't masquerade as green.)
- **`gdscript_checker` (subprocess e2e)** — runs the REAL compiler via the running binary
  (`OS.get_executable_path()`) against a minimal temp project (`project.godot` + `bad.gd`/`good.gd`),
  awaits the `checked` signal: broken script → ERROR diagnostic on this file, clean → none,
  out-of-root path → no-op. This covers the whole compiler-diagnostics pipeline end-to-end.
- **Completion popup e2e** (`completion_e2e_test`) — a real `CodeEditorView` wired to
  `CompletionController`+`CompletionEngine`; `request_code_completion(true)` runs the full pipeline
  and `get_code_completion_options()` is asserted (local symbol offered with `KIND_FUNCTION`; type
  position offers `Vector2`). This also covers **`CompletionItemMapper`** through a real trigger
  (the only context where the popup list actually populates).
- Refactor: `_write`/`_rmtree` moved into `test_case` (shared by `temp_dir_test_case` + the checker
  suite). New base list documented in `CLAUDE.md`.

**Remaining:** the find/search/diagnostics/trait controllers (panel/view doubles or scene e2e),
the as-you-type fixes in `code_editor_view` (now reachable via `_await_frames` — not yet written),
the shell key→feature dispatch (full-boot side effects), and the rest of `ui/` + `editor_shell`.

---

## 2026-06-20 — As-you-type fixes e2e (46 suites / 191 cases)

`code_editor_typing_test` drives the signature typing transforms through a real `CodeEditorView`:
seed the line with `set_document_text` (suppresses the signal), insert the trigger char, then
`await _await_frames(2)` for the deferred `text_changed` → `_apply_typing_fixes` to run, and assert
the rewritten line. Covered: new-line keyword sugar (`v`→`var `), vector abbrev (`v2 `→`Vector2 `),
func-parens (`func foo `→`func foo()`), return-arrow (`func foo()-`→`func foo() -> `), zero-float
(`= 00`→`= 0.`), and the Dictionary `[`→`{` value fix. (Quick-symbol / input-shifting stay off by
default, so they're not exercised here.)

---

## 2026-06-20 — Find/Search controller coordination e2e (48 suites / 198 cases)

Drove the real bar/panel + a real view through the controllers (their pure cores `TextSearch`/
`ProjectSearch` were already covered; this covers the *coordination*).

- **`find_controller`** — a real `FindBar` + `CodeEditorView`: `bar.open("foo")` selects the nearest
  match (caret moves), `find_next`/`find_prev` navigate and **wrap**, `replace_all` (with
  `bar._replace.text` set) rewrites the buffer, and the bar shows `"1 / 3"`. Action signals are
  emitted directly on the bar (same as a button press).
- **`search_controller`** — a real `SearchPanel` over a temp project: `search_submitted` →
  `_run` → `ProjectSearch` → `panel.show_results` (asserted via the summary `"2 in 2 files"`); and
  `result_activated(path,line,col)` → re-emitted as `open_requested(path,line)` (column dropped).

---

## 2026-06-20 — Trait + Diagnostics controller e2e (50 suites / 207 cases)

- **`trait_controller`** — driven through its injected IO callables with an in-memory file map:
  `on_file_saved(def)` registers the trait (`trait_names`), `expand_import` inserts the read-only
  mirror block into a real view (no-op for an unknown trait), and the headline path — **saving a
  definition re-syncs every stale mirror project-wide**: a host's `(from …)\nold body\n#endregion`
  is rewritten to the canonical body and captured via the `write_closed` callable, with
  `mirrors_synced(1)`.
- **`diagnostics_controller`** — the 3-source merge (compiler/lint/trait) per file: the compiler
  source is simulated by emitting the checker's `checked` signal directly (no subprocess), lint via
  `lint_now`; asserts merge (error+warning = 2), `totals_changed` counts, `clear_compiler` leaves
  lints, and `request_lint` applying after the debounce (timer `timeout` fired directly).

This effectively completes the **behavioral** backfill — every controller with real logic is now
covered. What's left is thin/whole-app: `auto_type` (deferred view edit), `project_diagnostics_runner`
(subprocess batch), the remaining `ui/` widgets (tabs/dialogs/menus/highlighter factory), and the
full-boot `editor_shell` (incl. the `_dispatch_shortcut` glue).

---

## 2026-06-20 — AutoType + project-scan runner; behavioral backfill complete (52 suites / 213 cases)

- **`auto_type_controller`** — leaving a line rewrites an untyped/inferred decl to an explicit type
  (`var x := 5` → `var x: int = 5`), via the deferred `_rewrite` (awaited with `_await_frames`);
  gated by the toggle; ambiguous values (`foo + bar`) left untouched.
- **`project_diagnostics_runner`** — the on-demand scan, driven by a no-op **FakeChecker** subclass
  (records `check()` calls; tests emit `checked` to advance) so the queue logic is deterministic
  without the real subprocess (covered separately): lint-only when the compiler is disabled
  (instant finish), full scan advancing through the file queue with `progress`/`finished`, and the
  start-while-running cancel toggle.

**Behavioral coverage is now complete.** Every class that carries logic — intel, features (helpers/
sugar/fixers/linter/traits), all controllers, Settings-backed stores, the subprocess + completion +
find/search + diagnostics + trait-sync pipelines — is tested (52 suites / 213 cases, async runner,
zero-assertion guard). **Intentionally NOT unit-tested** (presentation / whole-app, low logic value):
the remaining `ui/` widgets (tab strip, editor group strip, dialogs, menus, status bar, docs overlay,
highlighter factory) and the full-boot `editor_shell` + its `_dispatch_shortcut` key→feature glue
(side-effecting boot — manual/full-e2e only). Optional future: CI (GitHub Actions running
`run_tests.ps1` with `GODOT_BIN`).

---

## 2026-06-20 — Cross-feature interaction tests (54 suites / 219 cases)

Added deliberate "feature vs feature" tests (beyond the existing pipeline/merge e2e — diagnostics
3-source merge, completion stack, trait propagation, find/search):

- **`lint_quickfix_integration`** — for each lint rule with an auto-fix (untyped decl, signal-by-name,
  string dict key, name argument): the linter flags the line, the fix rewrites it, and **re-linting
  the result is clean**. Guards against `GdLinter` and `QuickFix`/`SignalCallFix` drifting apart (a
  fix that doesn't actually resolve what was flagged would fail here).
- **`editor_interaction`** — typing-assist vs autocomplete: a *structural* fix (`v`→`var `) **suppresses**
  the completion request for that keystroke, while a plain word char (`a`) **requests** completion.
  (Covers the `_apply_typing_fixes` returns-true → skip `_maybe_autocomplete` branch via the live view.)
---

## 2026-06-20 — Windows EXE build workflow (AI-driven revision testing)

Since the project is AI-agent driven, the user rarely opens the Godot editor and prefers to
revision-test against a built Windows executable rather than playing the scene each time. Added a
one-command export path:

- **`export_presets.cfg`** — a single `Windows Desktop` preset, `x86_64`, **PCK embedded**
  (`binary_format/embed_pck=true`) so the output is a single self-contained `build/godot-ide.exe`.
  `exclude_filter="tests/*, *.md, _intel_debug.log"` keeps test/doc files out of the shipped build.
  `script_export_mode=2` (compiled-bytecode where applicable). Console wrapper left on (default).
- **`build_exe.ps1`** — root build script mirroring `tests/run_tests.ps1` conventions (`GODOT_BIN`
  override, default exe path). `--export-release` by default, `-Debug` switch for a console build.
  Ensures `build/`, runs the export, reports size, propagates the exit code (0 ok / 1 fail).
- **`.gitignore`** — added `/build/` (EXE artifacts are not source). `export_presets.cfg` IS
  committed (it's config).

**One-time prerequisite:** the `4.6.1.stable` export templates must be installed at
`%APPDATA%\Godot\export_templates\4.6.1.stable\` (Godot → Editor → Manage Export Templates →
Download and Install). Without them the export fails with an explicit "No export template found"
error naming the exact expected path. Verified the preset is otherwise valid — Godot parsed it and
reached the export step before failing solely on the missing templates.

**Token cost note (the user's actual question):** adding an export step per change is negligible in
tokens — it's one shell command whose output is a handful of progress lines; cost does not scale
with project disk size or EXE size. The real cost is wall-clock (seconds) and disk.

## 2026-06-20 — New app icon + Windows .exe icon

Replaced the default Godot robot `icon.svg` with a custom dark IDE badge (multi-tab strip,
syntax-highlighted code lines, glowing caret, status-bar accent) — mirrors the app's own layout
(tabs → code → status bar), unmistakably not the Godot bot. `config/icon` already points at it,
so it's the window/taskbar icon.

For the **Explorer .exe thumbnail** (a separate slot from the in-app icon): generated a
multi-resolution `icon.ico` (16/32/48/64/128/256) and wired it into `export_presets.cfg`
(`application/icon` + `application/console_wrapper_icon` = `res://icon.ico`). Verified embedded via
`[System.Drawing.Icon]::ExtractAssociatedIcon` on the built exe.

**Regenerate `icon.ico` after editing `icon.svg`:** render the SVG to PNGs at the six sizes with a
throwaway `SceneTree` script (`load("res://icon.svg").get_image()` → `resize` → `save_png`), then
pack them into an ICO with Python stdlib `struct` (ICONDIR + 16-byte ICONDIRENTRY per image, PNG
bytes appended; width/height byte = size, 0 for 256, planes=1, bitcount=32). No ImageMagick/Pillow
needed.

## 2026-06-20 — Shadowed-name lint (Godot members/globals → ERROR)

New filter requested by the user: declaring an identifier whose name collides with a Godot built-in
is, in stock Godot, only a *warning* (`SHADOWED_VARIABLE_BASE_CLASS` / `SHADOWED_GLOBAL_IDENTIFIER`,
and those aren't even reachable headless). We now surface it as an **ERROR**.

New focused class `features/shadow_lint.gd` (`ShadowLint`, SRP — not folded into `GdLinter`, which
is text-only/no-ClassDB). `ShadowLint.check(text) -> Array[Diagnostic]`, pure + stateless aside from
a per-base ClassDB name cache. It:
- reads the base via `DocumentScanner.extends_base` (empty ⇒ `RefCounted`);
- builds the shadow set = base-class members incl. inherited (`ClassDbIndex.members_of(base)`, using
  `item.text` for the name) **+** globals (`GdScriptLexicon.GLOBAL_FUNCTIONS/GLOBAL_CONSTANTS/
  BUILTIN_TYPES` + every `ClassDB.get_class_list()` engine class name);
- scans masked lines (`GdCodeMask.code_only`) for three binding forms — `var`/`const` decls, `func`
  parameters, and `for` loop vars — and flags any name in the set. Base-class hits report the
  `'name' shadows a '<Base>' member` message; global hits report `shadows a built-in Godot name`.
- Params are split on **top-level** commas only (`_split_top_level` tracks `()[]{}` depth) so a
  default like `origin := Vector2(1, 2)` isn't mis-parsed; each param name is its leading ident.

Limitation (documented in-class): when the script `extends` a *user* `class_name` or a path (not a
ClassDB class), only globals are checked — engine members inherited through the user chain aren't
resolved (would need `ProjectClassIndex` recursion). The common `extends Node/Control/Node2D/…`
cases are fully covered.

Wiring: new setting `editor/shadow_errors` (`SettingsKeys.SHADOW_ERRORS`, default on) + a
"Shadowed Godot names (error)" toggle in the Diagnostics section of the settings panel.
`DiagnosticsController` gains a 4th merged source `_shadow` (alongside compiler/lint/trait): run in
`_run_pending_lint` and `lint_now` (gated by `_shadow_enabled()`), threaded through
`all_diagnostics`/`clear_file`/`_merged`, with `clear_shadow()`. `editor_shell._on_setting_changed`
re-lints or clears on live toggle. Tests: `tests/unit/shadow_lint_test.gd` (8 cases — base member,
non-member clean, global function, param, comma-default, for-loop, no-extends/RefCounted default,
comment/string masking). Full suite 227 green; EXE rebuilt.

---

## 2026-06-20 — Live syntax-colour preview in the colour picker

The colour picker now previews the chosen colour **live on the editor** as the user
drags, and rolls back if they Cancel / press Esc / close the window (only Apply commits).

Mechanism — a transient, **non-persisted** preview layer added inside `SyntaxColorStore`
(the single owner of override state, so SRP holds): a static `_preview_id`/`_preview_color`
pair set via `set_preview(id, color)` / cleared via `clear_preview()`. `has()` and
`color_of()` report the preview for that one id exactly as a real override would, so the
**entire existing resolution cascade** (`SyntaxColors`) and `_rebuild_highlighters()` preview
it with no other change and **no disk writes** during the drag. Rollback is free — Settings
was never touched, so clearing the preview repaints back to the persisted colours.

`ui/color_picker_dialog.gd`: `ColorPicker.color_changed` → new `preview(color)` signal;
new `cancelled` signal fired by `_cancel()` (wired to the Cancel button + `close_requested`).
A `_committed` flag set in `_apply()` stops the trailing `hide()` from also firing `cancelled`.
Opening resets `_committed`; assigning `_picker.color` doesn't emit `color_changed`, so open
never fires a spurious preview.

`main/editor_shell.gd` wires the three signals: `_on_color_preview` stages
`SyntaxColorStore.set_preview` + rebuilds; `_on_color_picked` clears the preview then writes the
real override (as before); `_on_color_cancelled` clears the preview + rebuilds (rollback). Both
terminal handlers reset `_pending_color_id`.

Tests: 4 new cases in `tests/unit/syntax_color_store_test.gd` (preview reports as override,
preview doesn't persist, clear rolls back to the persisted colour, preview only affects its own
id) + an `after_test()` that clears the static preview so it can't leak between tests. Full suite
231 green; parse clean; EXE rebuilt.

**Fix (same day):** the live rollback only worked from the titlebar X. The base `PopupWindow`
closes on **Esc** by calling `hide()` directly, and the Cancel button / click-outside also just
hide — none reached the old `_cancel()` handler, so those close routes left the preview painted
on screen (though Settings was never written, so a restart still showed the original — the tell).
Fix: stop intercepting individual close routes and hook `visibility_changed` instead — any hide
that wasn't a committed Apply (`_committed`, set in `_apply()`) emits `cancelled`. `visible = false`
is set in `_ready()` *before* connecting the handler, so initial hide doesn't fire it. New suite
`tests/unit/color_picker_dialog_test.gd` (4 cases: preview on change, cancelled on hide, picked-not-
cancelled on apply, no cancel on open). Suite 235 green.

## 2026-06-20 — Fix: unreliable `build_exe.ps1` success/failure reporting

The build script's "Export FAILED" message was firing on builds that had actually
succeeded — a recurring false alarm every time an agent built the app. Root-caused
two separate, compounding bugs in this tool's non-interactive PowerShell execution
of native processes (neither is a problem in an interactive shell):

1. **Argument splitting on embedded spaces.** The preset name `"Windows Desktop"`
   (in `export_presets.cfg`'s `[preset.0] name=`) was intermittently delivered to
   Godot as two separate argv entries (`Windows` + `Desktop`), so Godot rejected it
   with `Invalid export preset name: Windows.` and aborted — a real failure, not a
   misreport. Fixed by renaming the preset to `"Windows"` (no space); `platform=`
   stays `"Windows Desktop"` (Godot's own platform id, unrelated to the CLI arg).
2. **Bare `&` native-process calls are unreliable here.** Even with the space fixed,
   `& $godot --headless --export-release ...` would sometimes silently no-op:
   zero stdout/stderr captured, `$LASTEXITCODE` left unset, output file untouched
   — with no exception or error visible. Switched to `Start-Process -PassThru -Wait`
   with explicit `-RedirectStandardOutput`/`-RedirectStandardError` file paths
   (under `build/export_stdout.log` / `export_stderr.log`, gitignored), which gives
   a reliable `.ExitCode` and never lost output across ~6 trial runs.

`build_exe.ps1` now treats `$proc.ExitCode -eq 0` AND the output file being
freshly written (`LastWriteTime -ge` a timestamp taken before the call) AND
`> 10MB` as the success condition — belt-and-suspenders, but the exit code alone
had already proven unreliable once today. Verified: 3 consecutive clean builds all
correctly reported OK, and a deliberately-invalid preset name still correctly
reported FAILED with the real Godot error surfaced from the log.

## 2026-06-20 — Reopen Closed Tab (`Ctrl+Shift+T`)

Added the close/reopen shortcut pair common to other IDEs and browsers, alongside the existing
`Ctrl+W` close (`ShortcutActions.CLOSE_TAB`). New `ShortcutActions.REOPEN_CLOSED_TAB`, default
`Ctrl+Shift+T` (matches VSCode/Chrome; no collision with existing defaults).

New `features/closed_tabs_history.gd` (`ClosedTabsHistory`, `RefCounted`, pure logic, SRP-isolated
from the shell) is a bounded (50-entry) LIFO stack of `{path, caret}`. `record()` bumps an
already-tracked path to the most-recent slot instead of duplicating it; `pop_next(is_open:
Callable)` walks back-to-front and discards (without returning) any path the caller reports as
still open elsewhere, so repeated presses skip tabs that got reopened some other way.

`EditorShell._record_closed(path)` is called at every *user-initiated* close site — `_close_active`
(`Ctrl+W`), `_on_tab_close_requested` (x-button/middle-click), and the tab context menu's
Close/Close Others/Close Right/Close All — capturing the path's last `_carets` entry just before
`store.close()` erases it (`_on_document_closed` clears `_carets[path]` synchronously). Deliberately
**not** recorded: `_move_doc` (dragging a tab to another split — the doc isn't closed, just
relocated to a different `EditorGroup`) and `_open_preview`'s preview-tab replacement (single-click
swapping the one reusable preview tab is an implementation detail, not a user "close"). Recording
both of those would silently mis-fire Reopen on ordinary split/preview workflows.

`_reopen_closed_tab()` (dispatched from `REOPEN_CLOSED_TAB`) pops the next closed-and-not-open path
via `_tree.has_path`, reopens it through the existing `_open_path` into `_active_group`, and restores
the caret saved at close time. New suite `tests/unit/closed_tabs_history_test.gd` (7 cases: LIFO
pop order, skip-already-open, caret round-trip, re-close bump-to-front, forget, and the 50-entry cap
evicting the oldest). Full suite (319 cases) green; parse clean; EXE rebuilt.

## 2026-06-20 — Navigate Back / Navigate Forward (`Alt+Left` / `Alt+Right`)

Added browser/IDE-style cursor-history navigation: `ShortcutActions.NAVIGATE_BACK` /
`NAVIGATE_FORWARD`, defaulting to `Alt+Left` / `Alt+Right` (matches browsers and VSCode; no
collision with existing defaults — chosen over JetBrains' `Ctrl+Alt+Left/Right` since this app's
other nav shortcut, `GO_TO_DEFINITION`, already follows the VSCode `F12` convention, and every
binding here is rebindable in Settings regardless).

**New pure-logic classes (SRP, mirrors `ClosedTabsHistory`'s split from `EditorShell`):**
- `features/focus_point.gd` (`FocusPoint`) — a tiny value class (`path`, `caret`), the project's
  "struct = plain GDScript class" pattern (same shape as `SearchMatch`), used instead of a
  string-keyed Dictionary entry.
- `features/navigation_history.gd` (`NavigationHistory`) — browser-style back/forward stacks of
  `FocusPoint`. `mark(path, caret)` records the position being left and clears the forward stack
  (a fresh navigation invalidates "forward", same as a browser). `back()`/`forward()` are exact
  mirrors: each pops its own stack and pushes the caller's *current* position onto the *opposite*
  stack, so retracing lands back where you started. Both stacks capped at 100 entries (oldest
  dropped) so a long session can't grow them unbounded.

**Wiring (`EditorShell`).** The hard part was choosing exactly one chokepoint per navigation so a
single jump is marked once — not zero or twice:
- `_on_active_changed` now calls `_mark_navigation_from(group.active_view)` **first**, capturing the
  outgoing view's path + last `_carets` entry before it's hidden/nulled. Since *every* navigation in
  this app that changes the active document — tab clicks, `_open_new_tab`/`_focus_path`, drag-to-
  another-group (`_move_doc`), F12/search jumps to a *different* file — flows through
  `DocumentStore.set_active` → `active_document_changed`, this one hook covers all of them generically.
  Guarded by `_restoring` (session restore isn't real navigation) and `_is_doc_path` (synthetic
  `godot-doc://` tabs are excluded, same as `ClosedTabsHistory` — `_open_path` can't reopen them).
- The one case `_on_active_changed` *can't* see: a same-file jump (F12 or a search result landing in
  the file you're already in) — `DocumentStore.set_active` no-ops when the path is already active, so
  no signal fires. `_focus_location` (the shared F12/search-result entry point) special-cases this:
  if the target path equals the current active path, it calls `_mark_navigation_from` itself before
  moving the caret; otherwise it leaves marking to `_on_active_changed` as above (never both, so never
  double-marked).
- `_jump_to_history(mover: Callable)` (`mover` = `_nav_history.back` or `.forward`, passed directly as
  a bound-method `Callable`) is the dispatch handler for both shortcuts: calls `mover` with the
  *current* position, jumps to whatever it returns (no-op if null — that direction's history is
  empty) via the existing `_open_new_tab`/`_focus_path`, and restores the saved caret. Sets
  `_navigating_history = true` for the duration — `_mark_navigation_from` checks this flag too, so
  following the jump (which itself fires `_on_active_changed` for a cross-file hop) doesn't re-mark
  the spot being left and corrupt the opposite stack.

New suites `tests/unit/focus_point_test.gd` (field holding) and `tests/unit/navigation_history_test.gd`
(8 cases: empty-stack null returns, mark→back round-trip, back→forward round-trip, mark clearing
pending forward history, LIFO pop order, and the 100-entry cap evicting the oldest). Full suite
(328 cases) green; parse clean; EXE rebuilt.

## 2026-06-20 — Fix: shortcut customization panel couldn't capture mouse buttons (Mouse 4/5)

The user wanted to rebind Navigate Back/Forward to the side mouse buttons (Mouse 4/5 — the
physical "Back"/"Forward" buttons most mice expose), but the Settings panel's capture box never
detected the press. Root cause: `ShortcutCaptureButton._gui_input` early-returned for anything that
wasn't `InputEventKey` — mouse buttons were never even looked at. More fundamentally, the whole
binding model (`ShortcutRegistry._bindings: Dictionary[StringName, int]`) only ever stored Godot's
packed keycode-with-modifiers int; there was no representation for "this action is bound to a mouse
button" at all.

**New `core/shortcut_binding.gd` (`ShortcutBinding`, static-only, SRP-isolated from the stateful
`ShortcutRegistry`)** packs *either* binding kind into the same int field: a keyboard combo is
stored as-is (Godot's packed keycode-with-modifiers, topping out around bit 30 for the modifier
mask), and a mouse button is stored as `(1 << 32) | button_index` — a flag bit far above the
keycode space, so the two kinds can never collide (`test_mouse_flag_does_not_collide_with_keycode_
space` checks the worst case: every modifier bit set). Deliberately only `MOUSE_BUTTON_XBUTTON1`/
`XBUTTON2` (Mouse 4/5) are bindable (`BINDABLE_MOUSE_BUTTONS`) — Left/Right/Middle/wheel already
drive core editing (click-to-place-caret, context menus, scroll), and letting a global shortcut
hijack one of those would break ordinary mouse use everywhere. `pack_event(event)` mirrors the
original key-only `match_action`'s semantics exactly for keys (no pressed/echo filtering — that's
still the caller's job, e.g. `EditorShell._shortcut_input` already filters before matching) but
*does* require `pressed` for mouse buttons (so a click-release pair doesn't fire twice). `label()`
renders a mouse binding as "Mouse Back Button"/"Mouse Forward Button" instead of feeding a flagged
int to `OS.get_keycode_string` (which only understands real keycodes).

**`ShortcutRegistry.match_action`/`display_of`** now delegate to `ShortcutBinding` and take a plain
`InputEvent` (was `InputEventKey`) so a mouse-button event can be matched too; `rebind`/`binding_of`
were already opaque-int and needed no change. `Settings.set_int`/`get_int` round-trip the larger
(>2^32) mouse-flagged values fine — `ConfigFile` stores full 64-bit ints, no truncation.

**`ShortcutCaptureButton`** now branches on event type: `InputEventKey` goes through the existing
modifier-required capture logic unchanged; `InputEventMouseButton` accepts a press of a bindable
button (Mouse 4/5 only) and emits the same `captured(packed: int)` signal — so `SettingsPanel`
needed **zero** changes; it was already binding-kind-agnostic.

**`EditorShell` runtime dispatch.** Mouse-button presses never reach `_shortcut_input` — Godot only
ever routes `InputEventKey`/`InputEventShortcut` there, by design. Added `_input(event)` (which
*does* see every event type and fires before GUI dispatch, mirroring `_shortcut_input`'s priority
over the focused CodeEdit) to catch a bound mouse button and dispatch it exactly like a keyboard
shortcut, including `set_input_as_handled()` so it doesn't fall through to anything else.

New suites: `tests/unit/shortcut_binding_test.gd` (10 cases covering pack/unpack/label for both
binding kinds and the no-collision guarantee), `tests/unit/shortcut_capture_button_test.gd` (7
cases — the regression test is `test_mouse_back_button_is_captured_while_armed`, which fails
against the old code), plus 2 new cases in `shortcut_registry_test.gd` for mouse-bound rebind +
match + display. Full suite (347 cases) green; parse clean; EXE rebuilt. No default bindings
changed — this only makes the capture box (and the underlying match/display plumbing) recognize
Mouse 4/5; the user still rebinds Navigate Back/Forward to them manually via Settings.

## 2026-06-20 — Fix: Navigate Back/Forward never recorded history (single-click preview browsing)

User reported Navigate Back/Forward did nothing — via the default Alt+Left/Right, a custom binding,
or Mouse 4/5. The pure `NavigationHistory` logic and all event delivery were actually fine; the bug
was in the **shell's marking integration**.

**Root cause.** `_mark_navigation_from` read the *outgoing* `EditorGroup.active_view` inside
`_on_active_changed` to learn the location being left. But the IDE's primary browsing gesture is a
**single click in the file tree = preview tab**, and `_open_preview` CLOSES (frees) the previous
preview's view *before* the new document activates. So by the time `_on_active_changed` fired,
`group.active_view` was already `null` → the mark was skipped every time → the back/forward stacks
stayed empty → pressing the shortcut was a correct no-op on an empty history. (The earlier headless
tests masked it: rapid `open()`s left the preview tabs promoted to permanent, so the outgoing view
survived and marks landed — the bug only appears with real preview-replacement timing.)

**How it was found.** GUI automation via OS keystroke injection (`SendKeys`) proved unsafe here —
Windows focus-stealing prevention meant synthetic keys could land in *other* open apps, so that
approach was abandoned. Instead the app drove **itself**: a temporary `_ready` hook (env-gated)
opened files and pushed real `InputEventKey`/`InputEventMouseButton` through `Input.parse_input_event`
in a **real window** (not headless — headless `DummyDisplayServer` doesn't route GUI focus/consumption
faithfully). Debug logging to `_intel_debug.log` then showed `[nav] jump from … (can_back=false)` —
delivery worked, history was empty — and `view_null=true` on every mark, pinpointing the freed-view
read. All scaffolding was removed after root-causing.

**Fix — new `features/navigation_tracker.gd` (`NavigationTracker`, SRP).** It wraps
`NavigationHistory` and tracks its *own* "current location" (path + caret), updated via
`on_activated(path, caret, suppress)` and `on_caret_moved(path, caret)` — so recording the leaving
location no longer depends on a live view that preview-replacement may have freed. The shell now:
- `_on_active_changed` → `_nav.on_activated(doc.path, caret, _restoring or _navigating_history)`
  (doc-page tabs are skipped, so leaving one returns to the last real file);
- `_on_view_caret_moved` → `_nav.on_caret_moved(...)` keeps the leaving caret exact even though
  `_carets[path]` is erased when the preview tab closes (the tracker holds its own copy);
- `_focus_location` same-file jump → `_nav.record_current()` (no active-change fires for a same-doc
  jump); cross-file jumps are recorded automatically by the `on_activated` above;
- `_jump_to_history(go_back: bool)` pops `_nav.back()`/`.forward()` and jumps, guarding
  `_navigating_history` so the resulting active-change doesn't re-record the jump.
`_mark_navigation_from` / the old `group.active_view`-based marking and the `NavigationHistory`
instance on the shell are gone (the tracker owns it).

**Verified** end-to-end in a real window through the genuine input pipeline: browse a→b→c by
single-click preview, then Alt+Left → b, Alt+Left → a, Alt+Right → b (all confirmed via the debug
log before the scaffolding was removed). New suite `tests/unit/navigation_tracker_test.gd` (8 cases;
the regression guard is `test_records_leaving_location_across_a_switch` — records with no view
reference at all). Full suite (355 cases) green; parse clean; EXE rebuilt.

_Note: this was purely a marking bug — the Mouse 4/5 plumbing from the prior entry was already
correct; it just had no history to act on. The rapid-open debug harness also surfaced a latent,
pre-existing `auto_type_controller._rewrite` deferred-call error (a freed view reaching the deferred
call) — unrelated to navigation; fixed in the next entry._

## 2026-06-20 — Fix: `auto_type_controller._rewrite` errored on a view freed before its deferred call

Surfaced by the navigation debug harness above (rapid programmatic open/close): `on_line_left` does
`_rewrite.call_deferred(view, line_index)`, but the view can be freed before the deferred call runs
(its tab closed in between — e.g. preview-tab replacement on a fast switch, or closing a tab right
after the caret left a line). Passing a *freed* Object to a deferred call's typed
`view: CodeEditorView` parameter fails the argument conversion **before** the function body executes
("Cannot convert argument 1 from Object to Object"), so an in-body `is_instance_valid` guard can't
catch it. Fix: defer by `view.get_instance_id()` (an int) and resolve it inside via
`instance_from_id(id) as CodeEditorView`, which is null when the view is gone → clean no-op. New
regression test `test_freed_view_before_deferred_rewrite_does_not_error` (frees the view between
scheduling and the deferred fire; before the fix it logged the SCRIPT ERROR). Full suite (356) green;
parse clean; EXE rebuilt.

## 2026-06-20 — Navigate Back/Forward redesigned to the VSCode/Rider model (intra-file + cross-panel)

The prior fix made history record on document switches, but the user reported it still felt wrong:
it (1) ignored cursor jumps *within* the same tab, and (2) only considered the primary panel — both
unlike VSCode/Rider. The earlier tests passed because they asserted the implementation, not the
intended behaviour; the new tests below encode the behaviour so it can't regress.

**`NavigationTracker` rewritten** around the VSCode/Rider "significant move" model. It keeps a single
"current location" (path + caret) fed by `note(path, caret)` from *every* cursor event of whichever
view is focused in *any* panel, and records a back-history entry when the move is a **jump**:
- a different file/tab/panel (any distance), or
- a same-file caret move of `>= JUMP_LINE_THRESHOLD` (10) lines.
Small line-by-line moves just follow the cursor (no noise); a run of small moves that *accumulates*
past the threshold still doesn't record (distance is measured against the immediately-previous
position, not a distant anchor — matches VSCode). `set_suppressed(true/false)` brackets programmatic
jumps (Back/Forward, F12, search, session restore) so the resulting cursor events update "current"
without recording. `record_current()` force-records for explicit nav commands (F12/search) even over
a short hop.

**Shell wiring (`editor_shell.gd`):**
- `_on_view_caret_moved` → `_nav.note(...)` (this is what now captures intra-file jumps);
- `_on_active_changed` → `_nav.note(...)` (tab switches);
- **new** `_on_view_focus_entered(group)` replaces the bare `focus_entered → _set_active_group`
  binding: focusing a *different split panel* doesn't change that panel's active document (so fires
  no `active_document_changed`), so this notes the newly-focused view's location — that's what makes
  Back/Forward span panels, gap #2;
- `_focus_location` (F12/search/problems) → `record_current()` + suppress around the jump;
- `_jump_to_history(go_back)` → `_nav.back()/forward()`, then `_focus_path` focuses whichever panel
  holds the target (cross-panel) or opens it in the active panel; suppressed so it doesn't re-record;
- `_restore_session` brackets the restore in `set_suppressed` (restoring tabs isn't navigation).
Removed the `_navigating_history` bool (the tracker owns suppression now).

**Verified** end-to-end in a real window through the genuine pipeline (self-driving hook, removed
after): intra-file caret 5→60 then Back → returns to line 5; and with a split, focus panel A then
Back → focuses the file in panel B. New `tests/unit/navigation_tracker_test.gd` rewritten to 9
behaviour specs — `test_large_same_file_jump_records_origin` (gap #1),
`test_switching_file_or_panel_records_origin` (gap #2), plus threshold/no-noise/suppression/round-trip
cases that would have caught the original miss. Full suite (357) green; parse clean; EXE rebuilt.

_The user has bound Navigate Back/Forward to Mouse 4/5 via the (now-working) Settings capture box —
confirmed in their `settings.cfg` and left untouched. Those triggers reach `_input` and dispatch
correctly; the only thing that had been missing was the history for them to act on._

## 2026-06-20 — Navigate Back/Forward: index-based history (fixes ping-pong + confirms global)

User reported two remaining defects: pressing Back twice **ping-ponged** (oscillated between two
positions instead of walking older), and it felt like each panel had its own history. Root cause of
the ping-pong was the *algorithm*: `NavigationHistory` was two stacks where `back()` popped one and
pushed the *current* location onto the other. Combined with the jump's landing cursor events being
re-recorded, repeated Back bounced. The "per-panel" feel was a symptom of the same corruption (there
was always a single shared tracker).

**`NavigationHistory` rewritten as the standard browser model**: one `Array[FocusPoint]` + a current
`_index`. `push(path, caret)` truncates forward history beyond the index, appends, points the index
at it. `back()`/`forward()` only **move the index** (no re-pushing), so Back, Back deterministically
visits older entries — ping-pong is structurally impossible. `current()` exposes the indexed entry;
`clear()` resets.

**`NavigationTracker` adapted**: it still detects jumps (different file/panel, or same-file move of
>= 10 lines) and feeds one global history from every panel's cursor events, but now **dedups against
the current entry** — a note that lands on `current()` (a Back/Forward jump settling, or re-reporting
the same spot) does NOT push, so the landing can't fork the timeline. `back()/forward()` also sync
the tracker's "last cursor" to the result so a follow-up small move isn't misread as a new jump.
Added `reset_to(path, caret)` (used after session restore to seed a single clean entry instead of a
back-trail through the reopened tabs) and `record(path, caret)` (explicit F12/search origin+target).

**Shell**: `_focus_location` now records origin then destination as two entries (suppressing the
jump's intermediate cursor noise); `_restore_session` calls `reset_to` with the restored active
location; `_jump_to_history` unchanged in shape (suppress around the jump; the dedup is the real
backstop against deferred caret events escaping the suppression window).

**Verified** end-to-end in a real window through the genuine pipeline (self-driving hook, removed):
- repeated Back: browse a→b→c, Back→b, Back→a (not ping-pong to c), Forward→b. ✓
- cross-panel: file a in panel 1, b in panel 2; focus panel 1 then Back → focuses b in panel 2. ✓

Tests rewritten as behaviour specs: `navigation_history_test` gains
`test_repeated_back_walks_strictly_older` and forward-truncation/cap cases; `navigation_tracker_test`
gains `test_repeated_back_walks_older_not_pingpong` and `test_landing_note_does_not_fork_history`
(both fail against the old two-stack design). Full suite (359) green; parse clean; EXE rebuilt.

## 2026-07-03 — Settings panel: expandable toggle rows + tighter label/control spacing

User wanted (1) toggle rows to optionally expand into a practical code sample of what the
setting does, and (2) less dead space between a row's label and its control (the old `_row()`
gave the label `SIZE_EXPAND_FILL`, stretching it across the whole panel width and pushing the
control to the far edge).

**New data file `ui/settings_toggle_examples.gd` (`SettingsToggleExamples`)**: mirrors the
`DocEntry`/`DocsCatalog` shape — a `Dictionary[StringName, String]` keyed by `SettingsKeys`
toggle consts, `example_for(key)` returns a short before/after snippet or `""`. Populated for
23 of the 24 settings-panel toggles; `LOG_ENABLED` ("Debug logging") deliberately has none —
no code sample applies, so its row gets no disclosure control ("where it makes sense").

**New component `ui/settings_toggle_row.gd` (`SettingsToggleRow`, extends `VBoxContainer`)**:
owns one toggle end-to-end (label, `CheckButton` wired to `Settings.get_bool`/`set_bool`,
optional ▸/▾ disclosure button — same shape as `strenum_panel.gd`'s collapse button — that
reveals a bordered code-sample panel below, styled like `docs_overlay._code_block`). The label
gets a shared fixed `custom_minimum_size.x` (`LABEL_MIN_WIDTH = 300`) instead of expand-fill, so
the control sits close to the label and every row still lines up in a column.

**`ui/settings_view.gd`**: `_add_toggle` now just appends a `SettingsToggleRow`; `_row()` (still
used by `_add_number`/`_add_button`/`_add_shortcut_row`) applies the same `LABEL_MIN_WIDTH`
treatment so all row kinds are visually consistent.

Tests: `tests/unit/settings_toggle_examples_test.gd` (known key → non-empty, unknown key →
empty), `tests/unit/settings_toggle_row_test.gd` (disclosure presence toggles body visibility;
absent when no example; checkbox still round-trips through `Settings`). Full suite (668) green;
parse clean; EXE rebuilt.

## 2026-07-03 (v2) — Settings code samples: real syntax colors, not one flat color

Follow-up: the code samples added above were rendered as a single flat green (`ThemeProvider.STRING`)
Label, same shallow approach as `docs_overlay._code_block`. User asked for the real editor syntax
colors instead.

**New `features/code_sample_highlighter.gd` (`CodeSampleHighlighter`)**: pure/static,
`to_bbcode(text) -> String`. Hand-scanned character-by-character (no regex — samples are short UI
strings, not real parsing) recognizing `#` comments, `&"…"`/`&'…'` StringName literals vs plain
`"…"`/`'…'` strings, numbers, and words — classifying words against `GdScriptLexicon.KEYWORDS` /
`BUILTIN_TYPES` / `GLOBAL_FUNCTIONS` (the same shared vocabulary `GdScriptHighlighterFactory` uses
for the real CodeEdit highlighter), a trailing `(` (function call), or `ALL_CAPS` (constant);
everything resolves through `SyntaxColors` so a user's syntax-color overrides apply here too, not
just ThemeProvider defaults. Emits `[color=#hex]…[/color]` spans; literal `[`/`]` in a sample are
escaped to `[lb]`/`[rb]` so they don't get parsed as BBCode tags.

**Gotcha hit and fixed**: the first `_escape` used chained `raw.replace("[", "[lb]").replace("]",
"[rb]")` — the replacement text `[lb]`/`[rb]` itself contains brackets, so the second `.replace`
re-matched brackets introduced by the first, corrupting `[lb]` into `[lb[rb]`. Fixed with a single
character-by-character pass instead of two sequential global replaces.

**`SettingsToggleRow._code_block`**: swapped the flat-colored `Label` for a `RichTextLabel`
(`bbcode_enabled = true`, `fit_content = true`, `scroll_active = false`,
`.text = CodeSampleHighlighter.to_bbcode(text)`).

Tests: `tests/unit/code_sample_highlighter_test.gd` — keyword/string/StringName/number/comment each
get their real color, brackets are escaped, and a mixed sample isn't one flat color (the regression
this fixes). Full suite (675) green; parse clean; EXE rebuilt.

## 2026-07-04 — Rider-parity hardening for Enter/Tab/Dot dispatch + real `tests/e2e/` suite

User reported flaws in how autocomplete/code-recommendation interacts with Enter, Tab, Dot, and
as-you-type sugar, and asked for Rider-IDE parity plus tests covering cross-feature interaction.
Investigation (3 parallel Explore agents + direct reads) confirmed the entire dispatch lives in
`ui/code_editor_view.gd` as two hard-coded chains: `_gui_input()` (raw Enter/Tab/Dot) and
`_apply_typing_fixes()` (ordered as-you-type sugar), and found real gaps:

**Chain-B popup-cancel asymmetry (fixed).** The Enter-only sugar family (`_try_dict_key_scaffold`
→ `_scaffold_first_entry`/`_scaffold_continuation_entry`, `_try_expand_trait`, `_try_expand_strenum`,
`_try_add_return_type`, `_try_expand_var_value`) never called `cancel_code_completion()` before
mutating, unlike their Chain-A siblings (`_try_commit_postfix`/`_try_commit_override`), which always
do. Added `cancel_code_completion()` to each, right after its early-return guards. (One line each,
placed *inside* every function rather than wrapped once around the `or`-chain — a wrapper would
have cancelled the *new* popup `_scaffold_first_entry`/`_scaffold_continuation_entry` deliberately
re-request at the end of a successful scaffold.)

**Tab-parity (the main feature ask).** `_gui_input`'s Enter-only sugar chain (line ~261) now also
matches `KEY_TAB`, mirroring Chain A's existing `KEY_ENTER || KEY_KP_ENTER || KEY_TAB`. Tab now
commits dict-key-scaffold/trait/strenum/force-return-type/var-value-sugar exactly like Enter,
matching Rider's "Tab confirms the live template" behavior. Chain A is still checked first (plain
`elif` ladder), so a selected postfix/override completion still wins over a Chain-B sugar on the
same keystroke — no new logic needed for that ordering guarantee.

**Var-value-sugar dedup.** `_expand_var_value()` (space-trigger) and `_try_expand_var_value()`
(Enter/Tab-trigger) each re-implemented the same enabled-check + string/comment-guard + rewrite
call. Extracted `_resolve_var_value_rewrite(line_text)`; both entry points keep their own
trigger-shape guard and mutation strategy, delegating just the shared resolution.

**Auto-type → diagnostics re-validation gap (fixed).** `AutoTypeController.on_line_left` defers its
rewrite via `call_deferred` (view-lifetime safety, confirmed via the 2026-06-20 entry above — NOT a
sequencing choice), while `editor_shell.gd`'s `_on_view_line_left → _validate_doc` (connected to the
same `line_left` signal) runs synchronously. A stale comment claimed validation ran "AFTER
auto-type"; reading `apply_explicit_type` showed it suppresses `text_edited` entirely for this
rewrite, so nothing ever re-armed validation against the auto-typed text. Added a narrow
`AutoTypeController.rewrite_applied(doc)` signal, emitted only when a real change lands; shell
connects it to a new `_on_auto_type_rewrite_applied` → `_validate_doc(doc)`. Comment corrected to
describe the real ordering.

**New `tests/e2e/` directory** (previously reserved-but-empty per `CLAUDE.md`) — three focused
suites driving the REAL dispatcher instead of calling internal `_try_*` helpers directly:
- `gui_input_dispatch_test.gd` (12 tests): postfix/override commit via real `_gui_input(InputEventKey)`
  for both Enter and Tab, the dot accept-and-continue regression guard, var-value/dict-scaffold/
  force-return-type/strenum-expand via the real dispatcher (Tab-parity proven end-to-end), and two
  tests pinning the real, empirically-verified invariant that Chain B must NOT fire while an ordinary
  completion is auto-selected (`idx >= 0`) — Godot's `update_code_completion_options(true)` was
  probed headlessly and found to always either auto-select index 0 for a matching option or filter
  the list to empty; there is no reachable "popup open, nothing selected" state via the public API,
  so the tests target the real reachable invariant instead of a state that turned out to be
  unconstructible.
- `typing_fixes_chain_order_test.gd` (5 tests): real `_apply_typing_fixes()` ordering — bare `v` wins
  over vector-abbrev on an empty line, `v2` after `=` expands vector-abbrev not new-line-sugar, the
  stringname-const double-space expansion wins over the double-space-collapse fallback (and correctly
  falls back to collapse when the file has no `class_name`), plain double-space collapses.
- `auto_type_line_left_ordering_test.gd` (3 tests): mirrors editor_shell's exact `line_left` wiring
  order and proves the new `rewrite_applied` signal/fix.

**Gotchas hit while writing the e2e suite (now in CLAUDE.md):** `CodeEdit.caret_changed` (and so
`CodeEditorView.line_left`) does not fire synchronously from a scripted `set_caret_line` — confirmed
via a headless probe script to land on the *next* `process_frame`, not immediately and not within
the same synchronous call. And: a suite overriding `before_test()` without calling
`super.before_test()` silently skips `settings_test_case`'s `Settings.use_config_for_test(...)`
isolation — cost real debugging time (a test read `AUTO_TYPE_BY_VALUE` as disabled because it was
reading the live project config, not the isolated temp one).

Full suite (695) green; parse clean; EXE rebuilt.
