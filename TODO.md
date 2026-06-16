# About

This file list potential next features to be implemented. This should not be considered until explicitly discussed and planned with the AI agent.

# Rust (gdext) lib

At any moment, it could be evaluated using rust as background library for the features here. This IDE project would be responsible to build and provide the rust layer, and sharing with other godot projects the minimal required for just accessing the lib, not modify that, since this would be the IDE project responsibility.
This alternative, however, is not recommended, since the intial idea is expanding gdscript only using native gdscript, then, no extra work like DLLs would need to be handled. But in case the rust usage becames a very strong alternative against gdscript considering all features below, then, in this case we could evaluate its adoption from the beginning. Otherwise, use gdscript only but keeping notes of how that could be using a rust layer. 

# Custom Struct

Up to Godot 4.7, struct are still not oficially integrated on gdscript. So the idea here would be mimics their behaviour, but actually use current native godot features on the backend.
I thought a possible implementation would be having godot typed Dictionaries having StringName keys and Godot.Variant value. This could simulate actual c#/rust struct.
This alternative is actually possible to use on current Godot, but the problem is user loses auto completion and type safety. So this is where our custom Godot IDE would works. We could allow the user to actually types "struct" instead of Dictionary, doing like a mask over gdscript. To this to work smoothly (and not breaking the script on default godot editor), we could either start working our code over a masked gdscript file, like ".gd2" or simply add this extra syntax into gdscript comments, and our IDE would visually mask the real implementation (the one potential working using dictionaries). Each strategy pros and cons should be evaluated and discuss.
Ideally, a user-made struct could be set as a variable/const type. 

# Custom Interfaces (traits)

Like the struct, interfaces are not gdscript native yet. So using similar strategies as described abpve, it would be great to provide interfaces as well. To simplify, they could be a struct only feature, so we wouldnt need to care making that also work for gdscript classes.
Ideally, one struct could have N interfaces implemented. 
Note, by the way, I am not sure about the best terminology and naming convention here.
Obviously that providing interfaces, it would be expected that autocompletation could natively understand and recommend further code.

# Global (and enhanced) Enums

Native godot enums are not global access, as they need to be declared inside classes. The idea here is not only enabling global enums like C#, but enhance them with more internal features like it is possible on rust. Inner features to be discussed.

# Auto-saving

Like VSCODE, it would be nice to dont need to continuasly manual saving each change.

# Enhanced tab controls

Middle mouse click to close tabs; single left click on FileSystem list to open the file on current tab; single mid click to open into new tab; right click to focus into opened file in the tab they are, or behave as left click if no file instance is opened, etc.

# Support inner typed collections

Native godot 4.7 arrays and dictionaries accept to have their items typed like Array[int] and Dictionary[StringName, float], however, user still cannot type inner collections like Array[Array[int]] or Dictionary[StringName, Dictionary[StringName, float]]. This would be great to have, but in case of previous implementation of struct, this priority could be lower.

# Red underline for syntax errors

Like when working with other code languages, it is common the IDEs to underline obvious syntax errors, like wrong typing, directly on script text. A quick description is then shown in case the user mouse hover the issue.
However, it is also common to have a botton panel listing the errors on any other broken scripts, which could be easily accessed on user left click.
In case of implementing this feature, it could be then enhanced further by a autofix using mouse mid click. However, this could be evaluated and discussed if really makes sense and could be implemented without complex changes.

# Yellow underline

Different from the red lines described above, yellow underlines usually stands for minor issues which dont break the code, but causes indicates some format or tabulation problems. Our IDE shold note providing yellow underlines, but directly auto fix them as user types, without breaking the typing flow. Best strategy to be discussed. Maybe having a timer and waiting a few seconds after user stops typing.

# Customized shortcuts

All commands should be available to be customized through a proper IDE settings window/panel.

# F2 to rename

The renaming feature should works exactly like the Jetbrains Rider does, as it is expected to rename not only the instances on focused tab, but also on other potentialy affected files.

# F12 Go to

We should enabling a command to moves the focus to the member declaration, like other IDEs do.

# Control F, Control Shift F

IDE should support quick find and replace on focused tab, and also a version to search on the whole project files.
Similarly, a command to find and list all memeber usage along the project files could also be evaluated and discussed.

# Auto Typing by value

Whenever user set a value to a variable or constant, if that variable was not previously typed, the IDE should auto add the type by inferring from the value set. The moment this occur can be discussed, but I speculate this could be done on the moment user change line or IDE panel focus.

# V2 and V2i

On user typing "v2" and then press space key, this should outcomes "Vector2", however, if user types v2i (space key not needed) it should outcomes Vector2i.

# StringName > String

The IDE should always recommend StringName typed before recommending String type.

# Quick symbols

Whenever user types number as first character of a line, this should outputs the character symbol related to that number on the keyboard. For instance, typing "2" would outputs "@", etc.

# Auto fix collection symbol

In case user types "[" for a Dictionary variable/const, this should auto adjusted to "{", since this is the Dictionary syntax expected. However, it is also expected that for either collection symbol entered, the IDE should also add the closing counterpart, but moving the typing cursor to be inside (in the middle of) them.

# Auto spaces

Whenever user types ":", it should auto add a space after that, however, in case of no space was added before the ":", that should also be auto included.
Same rule when user presses "=" after naming a var/const.

# Auto input shifiting

The math symbols "+" and "*" should be infered from the input character "=" and "8" if that makes syntax sense on the line. Same for the logical characters "!", "&&", and "||" instead of "1", "7" and "\".

# Hidden private members

Adding "_ " into private memebers is just a convention on gdscript, since that dont actually hide that member from external access. Since we have our own auto completion and recommendation, I probably makes sense to not show members which name starts with the "_" character.
No real private members implementation needed. For instance, the user could still access that privated members, however, we should not be showing.

# Auto Zero float value

Whenever user types double "0" after a "=" character (ignoring any spaces), it should outputs "0." since the command indicates a float.

# Auto "->" returning func type

Whenever user types "-" following a ")" like in "func foo()", this should outputs " -> " which is the godot syntax indicating a returning type of a function.

# One-line returning func

Similar to get property in C#, I want a simple one-line returning func. For instance, in C# we can use "public int Square(int x) => x * x;". I wonder how we could do something similar in godot by following the mask principles described on the first items in this TODO file. The func could or not have parameters.

# Overlay documentation panel  ✅ DONE (2026-06-16)

~~I want a Overlay panel over the tabs describing and giving examples of all IDE code features. ALT + HOME to show, ESC button to hide.
Also, internal buttons to move and dock the panel to right or down the main screen. to be able to work along opened tabs.~~

Implemented: `Alt+Home` shows / `Esc` hides a docs panel listing every IDE feature with examples;
header buttons dock it as a full **Overlay**, to the **right**, or **down** so you can work alongside
open tabs. See the CLAUDE.md "DONE — Overlay documentation panel" entry for the architecture.

