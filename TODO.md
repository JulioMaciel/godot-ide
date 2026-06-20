# About

This file list potential next features to be implemented. This should not be considered until explicitly discussed and planned with the AI agent.

# Rust (gdext) lib

At any moment, it could be evaluated using rust as background library for the features here. This IDE project would be responsible to build and provide the rust layer, and sharing with other godot projects the minimal required for just accessing the lib, not modify that, since this would be the IDE project responsibility.
This alternative, however, is not recommended, since the intial idea is expanding gdscript only using native gdscript, then, no extra work like DLLs would need to be handled. But in case the rust usage becames a very strong alternative against gdscript considering all features below, then, in this case we could evaluate its adoption from the beginning. Otherwise, use gdscript only but keeping notes of how that could be using a rust layer. 

# Access to GD Script documentation — SHIPPED 2026-06-20

Done (offline, ClassDB-sourced — see DEVLOG 2026-06-20):
- F12 on a Godot native type/member (no project source) opens a read-only reference **tab** built
  from ClassDB introspection (inheritance chain + properties/methods/signals/constants/enums).
- Hovering an engine symbol shows a floating **signature card** (kind · declaring class · signature)
  rendered as rich text.

Possible follow-ups (NOT started):
- Prose descriptions would require bundling Godot's `doc/classes/*.xml` (a build step + a few MB in
  the PCK). Deliberately deferred — see the "In-app ClassDB tab" decision in DEVLOG.
- Hover/F12 prose, and an online-docs deep-link, could layer on top of the bundled source if added.

