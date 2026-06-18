# About

This file list potential next features to be implemented. This should not be considered until explicitly discussed and planned with the AI agent.

# Rust (gdext) lib

At any moment, it could be evaluated using rust as background library for the features here. This IDE project would be responsible to build and provide the rust layer, and sharing with other godot projects the minimal required for just accessing the lib, not modify that, since this would be the IDE project responsibility.
This alternative, however, is not recommended, since the intial idea is expanding gdscript only using native gdscript, then, no extra work like DLLs would need to be handled. But in case the rust usage becames a very strong alternative against gdscript considering all features below, then, in this case we could evaluate its adoption from the beginning. Otherwise, use gdscript only but keeping notes of how that could be using a rust layer. 

# Contextual right editor click  ✅ DONE (2026-06-16)

Right clicking on the textual script editor, shows not useful options for a coding script context. I want to show contextual options and tools based on where the click was. 
Some of these options could be setting new colors to a type (like int, string, array, etc), their category (all numerics like color for int AND float types), or just a very specific for a specific case, like giving syntax color to custom user-made classes.
Also, regarding we could also have own syntax colors for our custom tools, like traits, stringname enums, etc. 
Also, a option to auto convert from default enums into our stringname enums (and viceversa) would also be interesting.

# Clearer FileSystem menu  ✅ DONE (2026-06-16)

The left file selection panel needs modern stylization for making it easier to read the names and their respective hierarchy level. Maybe rainbow tabulation by level, or some other options.

# Ribbon buttons position  ✅ DONE (2026-06-16)

The ribbon has to be minimal, icon based, and all over the file system panel, clearing that empty space over the tabs panel. Also, remove the open file button.

# Enhanced FileSystem panel  ✅ DONE (2026-06-17)

Left file selection panel should have Explorer common tools, like drag and drop to change file location, renaming and other expected basic features. Nothing too fancy.
Also enable the panel to autoresize to its content (considering only files lenght from expanded groups) by mid clicking the scrolling bar.
Also hide the ".gd" file extension, since is redundant. 

DONE: drag-drop move, right-click Open/Rename/Delete/New File, hide `.gd`, and autoresize-to-content
on a scrollbar mid-click.

# Clean UI  ✅ DONE (2026-06-16)

Remove that useless Autocomplete label from the right bottom corner of the main screen.

# Autohide Problems panel  ✅ DONE (2026-06-16)

As the problems panel auto shows up when script errors are detected, that should also auto hide if they are then fixed.

# Minimal Tabs UI  ✅ DONE (2026-06-16)

Remove the X button to close tabs. Just mouse mid click should be enough to the action.
Also hide the ".gd" file extension, since is redundant. 

# Multi tab panels  ✅ DONE (2026-06-17)

Implemented as VSCode-style split editor groups (arbitrary N nestable; one document lives in one
group / move semantics). Middle-click a file → opens in a second panel; drag a tab to a group edge →
splits there; drag to the centre → moves it in. Emptying a group collapses it; the layout survives a
restart. See the CLAUDE.md "DONE — Multi-panel split editor groups" entry.

Drag-and-drop tabs into other panels / new docked panels was BROKEN (the user saw it cap at 2 and
do nothing on drop) — fixed 2026-06-17: a CodeEdit/TabBar (mouse_filter STOP) swallowed Godot's drop
search before it reached the EditorGroup ancestor, so the drop handler never fired. Now the view and
tab strip implement their own drop handlers and forward to the group. Drag a tab to any group edge →
new docked panel on that side (arbitrary N); to the centre/tab-strip → move it in. Middle-click a
file in the tree → opens in another panel. See the CLAUDE.md drag-and-drop fix entry.

# Tabs contextual menu on right click  ✅ DONE (2026-06-16)

User should be able to pin tabs, close other, close to the right, etc.

# Sugar new line auto complete/recommendation  ✅ DONE (2026-06-16)

On empty (also no tabulation) new lines, by user input, editor should auto complete the predictable typing the user is going to do. for instance, typing 'v' would outputs "var ", 'co' -> "const ", cl -> "class ", 'f' -> "func ():" (but moving the typing position right before the first '(', since editor should expects the function name), etc. evaluate others.



