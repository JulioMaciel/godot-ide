# About

This file list potential next features to be implemented. This should not be considered until explicitly discussed and planned with the AI agent.

# Rust (gdext) lib

At any moment, it could be evaluated using rust as background library for the features here. This IDE project would be responsible to build and provide the rust layer, and sharing with other godot projects the minimal required for just accessing the lib, not modify that, since this would be the IDE project responsibility.
This alternative, however, is not recommended, since the intial idea is expanding gdscript only using native gdscript, then, no extra work like DLLs would need to be handled. But in case the rust usage becames a very strong alternative against gdscript considering all features below, then, in this case we could evaluate its adoption from the beginning. Otherwise, use gdscript only but keeping notes of how that could be using a rust layer. 

# Access to GD Script documentation — SHIPPED 2026-06-20 (v2, with full prose)

Done (offline, bundled Godot 4.6.1 doc XML — see DEVLOG 2026-06-20 "v2"):
- F12 on an engine symbol with no project source (engine class, builtin type like `String`/`Vector2`,
  or a global like `print`/`sin`) opens a read-only **rich-text documentation tab** with the full
  authored prose.
- Hovering an engine symbol shows a floating **doc card**: kind · declaring class · signature · prose.

Possible follow-ups (NOT started):
- Scroll-to-member when F12 targets a specific member (the RichTextLabel page opens at the top).
- Make cross-reference names in the prose clickable (open that class's doc tab).
- Refresh the bundled XML when upgrading Godot (re-clone `doc/classes` at the new tag).

