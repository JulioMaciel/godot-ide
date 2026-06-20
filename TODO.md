# About

This file list potential next features to be implemented. This should not be considered until explicitly discussed and planned with the AI agent.

# Rust (gdext) lib

At any moment, it could be evaluated using rust as background library for the features here. This IDE project would be responsible to build and provide the rust layer, and sharing with other godot projects the minimal required for just accessing the lib, not modify that, since this would be the IDE project responsibility.
This alternative, however, is not recommended, since the intial idea is expanding gdscript only using native gdscript, then, no extra work like DLLs would need to be handled. But in case the rust usage becames a very strong alternative against gdscript considering all features below, then, in this case we could evaluate its adoption from the beginning. Otherwise, use gdscript only but keeping notes of how that could be using a rust layer. 

# Proper testing solution — DONE (infra) / ongoing (coverage backfill)

Testing solution: an **in-repo runner** (`tests/framework/`, zero deps — GdUnit4 was
trialled then dropped). Unified convention in `tests/unit/<source>_test.gd`
(`extends "res://tests/framework/test_case.gd"`), run via `tests/run_tests.ps1`
(exit 0 pass / 1 fail). The "run tests after any change" rule is in `CLAUDE.md` (Testing
section + standing decision). See the 2026-06-19 DEVLOG entries.

**Status: 54 suites / 219 cases, all green — behavioral coverage complete.** Every class that
carries logic is tested: intel/ engine/indexes/resolver; features/ helpers, sugar, fixers, linter,
trait parse/sync/collision; all Settings-backed stores (via the `Settings.use_config_for_test`
seam); file-IO scanners; `auto_save`/`auto_format`/`auto_type` controllers; comprehensive shortcuts;
`editor_group_tree`; CodeEditorView (incl. the **as-you-type fixes**); the **`gdscript_checker`
subprocess** pipeline; the **project scan** runner; the **completion popup** (incl.
`completion_item_mapper`); **find/search** controllers; and the **trait** + **diagnostics**
controllers. Plus **cross-feature interaction** tests: lint↔quick-fix (a fix clears the lint it
triggered), typing-assist↔autocomplete (structural fix suppresses completion), the diagnostics
3-source merge, and trait def→mirror propagation. The runner has a zero-assertion safety net and
**async support**.

**Intentionally NOT unit-tested** (presentation / whole-app — low logic value):
- **`editor_shell`** incl. the `_dispatch_shortcut` key→feature glue: full boot is side-effecting
  (DEFAULT_PROJECT_DIR scan + real session read/autosave) — manual/full-e2e only.
- **`ui/` widgets** (tab/group strip, dialogs, menus, status bar, highlighter factory, docs overlay):
  presentation.
- Optional: CI wiring (GitHub Actions) running `run_tests.ps1` with `GODOT_BIN`.

# Organize temp files

Lets create a ".temp" folder and force any temporary file to be created there.

