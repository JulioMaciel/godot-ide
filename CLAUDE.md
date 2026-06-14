# This Godot Project

Intends to be a minimalist multi-tab Godot script focused editor. Having default Godot editor script as base, but enhancing with some fancy IDE features from VSCODE and Jetbrains Rider. Like better autocomplete, recommendations based on context, and auto highlighted compile errors in line. 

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

# Godot 4.5/4.6 engine notes

- **Shader Baker** — pre-compile shaders during export to eliminate runtime stutters (20× faster on Metal/D3D12): `Project > Export > Options > Shader Baker > Enabled`.
- **Stencil Buffer** — advanced 2D masking for fog of war, visibility, and portal effects: `RenderingServer.canvas_item_set_stencil(...)`.
- **SMAA Anti-Aliasing** — sharper than FXAA with moderate cost; preserves pixelart crispness at non-integer scales.
- **ObjectDB Profiler** — snapshots of the Object database to track memory/reference leaks between ECS and Godot: `Debugger > Monitors > ObjectDB`.
- **Chunk TileMap Physics** — merges tile collision shapes into larger bodies, drastically cutting physics overhead for tile-based games:
  ```gdscript
  # Previously: 1000 tiles = 1000 physics bodies
  # Now: 1000 tiles = ~10-20 chunk bodies
  tilemap_layer.use_chunk_physics = true
  ```

---

# Ongoing notes & decisions

- **RULE: Never create external memory files.** Do not write to any out-of-repo
  memory store (e.g. `~/.claude/.../memory/`, `MEMORY.md`). All durable project
  knowledge — decisions, conventions, context worth remembering — goes in this
  CLAUDE.md, in-repo and version-controlled.

Append focused, dated entries below as decisions are made.