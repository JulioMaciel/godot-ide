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
section + standing decision). Initial suite covers the pure-logic core (intel/ +
features/ helpers + core/session_store): 14 suites, 60 cases, all green. See the
2026-06-19 DEVLOG entries.

**Remaining (incremental backfill toward "all features covered"):**
- Node controllers (completion/auto-save/auto-type/auto-format, diagnostics, traits, find/search).
- UI / CodeEdit `scene_runner` e2e (mind the DummyDisplayServer caveats in `CLAUDE.md`).
- Remaining intel/ classes: `type_resolver`, `class_db_index`, `project_class_index`,
  `builtin_type_members`, `trait_index`, `completion_item_mapper` (needs a live CodeEdit).
- Other pure helpers not yet covered: `enum_strenum_convert`, `new_line_sugar`,
  `quick_fix`/`signal_call_fix`, `stringname_*`, `string_type_convert`, `trait_collision`,
  `gd_code_mask`, `editor_group_tree`, `shortcut_*`, `syntax_colors`/`syntax_color_*`.
- Optional: CI wiring (GitHub Actions) running `run_tests.ps1`.

# Organize temp files

Lets create a ".temp" folder and force any temporary file to be created there.

