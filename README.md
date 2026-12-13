# Godot IDE

A native, dark-only IDE for GDScript built with Godot 4.6. Godot IDE adds a
multi-tab editing experience and VS Code/Rider-inspired workflows to a
standalone desktop app.

## Features

- Multi-tab and split-editor workspace with persistent session and cursor state
- Project file tree with hidden-path, folder-color, and file-icon controls
- GDScript completion and type resolution using the bundled in-process code
  intelligence engine
- Go-to-definition, rename, hover documentation, signature help, and quick fixes
- Inline diagnostics, project-wide linting, problems panel, and quick navigation
- Find and replace, project search, and back/forward navigation
- Auto-save, auto-format, auto-type assistance, and configurable shortcuts
- Traits, string enums, snippets, and return-type helpers
- Engine documentation tabs and a customizable settings tab
- JetBrains Mono code font with optional ligatures

## Requirements

- Windows 10 or later
- Godot 4.6.1 or later
- PowerShell for the test and build scripts
- Godot 4.6.1 stable export templates for Windows builds

## Running from the editor

1. Open `project.godot` in Godot 4.6.1.
2. Run the project from Godot's editor.
3. Open a Godot project directory from the IDE's file tree.

The main scene is `main/editor_shell.tscn`.

The application restores the previous project, open tabs, caret positions, and
split layout on startup.

## Building a Windows executable

Install the Godot export templates and set `GODOT_BIN` if the executable is not
at the default Windows path used by the script:

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.6.1-stable_win64.exe"
.\build_exe.ps1
```

The release build is written to `build\godot-ide.exe`.

Use `.\build_exe.ps1 -Debug` for a debug export with console and stderr output.

## Running tests

Run the complete GDScript test suite from the project root:

```powershell
.\tests\run_tests.ps1
```

Filter the suite by a path substring:

```powershell
.\tests\run_tests.ps1 gd_linter
```

The test runner loads `tests/test_main.tscn` and exits with a failure status if
any suite fails or no tests are discovered.

## Project layout

```text
core/       Settings, shortcuts, session storage, and shared stores
documents/  Open-document data, document store, and file saving
features/   Editing controllers and language-intelligence features
intel/      Completion, class indexing, type resolution, and engine docs
main/       Top-level editor shell and startup coordinator
theme/      Dark theme, syntax colors, and diagnostic icons
ui/         Editor views, panels, dialogs, menus, and project file tree
tests/      GDScript unit and end-to-end test framework and suites
docs/       Bundled documentation assets
```

The IDE is implemented primarily in GDScript and keeps language intelligence
in-process rather than relying on an external language server. Major behavior
is split into focused controllers and helper classes.

## Default shortcuts

| Action | Shortcut |
| --- | --- |
| Save | `Ctrl+S` |
| Open | `Ctrl+O` |
| Settings | `Ctrl+,` |
| Find / replace | `Ctrl+F` |
| Project search | `Ctrl+Shift+F` |
| Force completion | `Ctrl+Space` |
| Go to definition | `F12` or `Ctrl+Click` |
| Rename | `F2` |
| Quick fix | `Ctrl+.` |
| Problems panel | `Ctrl+Shift+M` |
| Project diagnostics | `Ctrl+Shift+B` |
| Engine docs | `Alt+Home` |
| String enums panel | `Ctrl+Shift+E` |

Shortcuts are rebindable from the Settings tab.
