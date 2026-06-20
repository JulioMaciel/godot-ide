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

**Status: 45 suites / 185 cases, all green.** Covered: the whole pure-logic layer (intel/ engine +
indexes + resolver; features/ helpers, sugar, fixers, linter, trait parse/sync/collision); all
Settings-backed stores (via the `Settings.use_config_for_test` seam); file-IO scanners; the
`auto_save`/`auto_format` controllers; comprehensive shortcuts (every default round-trips + unique +
complete); `editor_group_tree`; a CodeEditorView e2e foothold; the **`gdscript_checker` subprocess**
pipeline; and the **completion popup** e2e (incl. `completion_item_mapper`). The runner has a
zero-assertion safety net and **async support** (`_await_frames` / `_await_until`).

**Remaining backfill toward "all features covered"** (each item lists its blocker):
- **As-you-type fixes** in `code_editor_view` (sugar/abbrev/dict-brace/etc.): now reachable via
  `_await_frames` (they fire on deferred `text_changed`) — just not written yet.
- **UI-coupled controllers** (`find`/`search`/`diagnostics`/`trait`/`auto_type`): need a
  `CodeEditorView`/panel double or scene e2e (pure cores already covered).
- **`project_diagnostics_runner`** (batch scan): subprocess-per-file; async like `gdscript_checker`.
- **Shell key→feature dispatch** (`_dispatch_shortcut`): full `EditorShell` boot is side-effecting
  (DEFAULT_PROJECT_DIR scan + real session read/autosave) — manual/full-e2e only.
- **More UI / CodeEdit** (tab/group, panels, dialogs, menus, highlighter factory, `editor_shell`).
- Optional: CI wiring (GitHub Actions) running `run_tests.ps1`.

# Organize temp files

Lets create a ".temp" folder and force any temporary file to be created there.

