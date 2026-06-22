class_name DocsCatalog
## Pure content: the catalog of IDE features shown in the docs overlay, each with a short example.
## Grouped by `section` (entries are emitted in section order; the overlay inserts a header when the
## section changes). Add a feature here and it shows up in the panel — no UI change needed.

const AUTOCOMPLETE := "Autocomplete"
const MATCH := "Match on enum"
const QUICK_FIX := "Quick fixes (Ctrl+.)"
const DIAGNOSTICS := "Diagnostics"
const NAVIGATION := "Navigation & search"
const TRAITS := "Traits"
const TYPING := "Typing helpers"
const EDITOR := "Editor"

static func entries() -> Array[DocEntry]:
	var e: Array[DocEntry] = []

	e.append(DocEntry.new(AUTOCOMPLETE, "Type-aware completion",
		"As you type, members of the receiver's resolved type are offered — including inherited and engine members.",
		"var s: Sprite2D\ns.   # texture, position, rotation, …"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Chain resolution",
		"Member chains resolve hop-by-hop, so the final type's members are listed.",
		"velocity.normalized().   # Vector2 members\nget_parent().   # Node members"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Force completion",
		"Trigger completion anywhere with Ctrl+Space (e.g. on an empty line or after an operator).",
		"Ctrl+Space"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Override engine methods",
		"At the class body, type a method-name prefix to get the overridable engine virtuals of the script's base (_ready, _process, _input…) as completions; picking one inserts a full typed stub.",
		"_pro   →   func _process(delta: float) -> void:\n           pass"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Await a signal",
		"After 'await', completion is constrained to signals: 'await receiver.' lists that object's signals; a bare 'await ' offers this script's own/inherited signals plus the create_timer timeout.",
		"await    →   pressed · timeout · get_tree().create_timer(0.0).timeout"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Enum-keyed Dictionary entry",
		"On Enter inside a Dictionary typed with an enum key, the next 'Enum.' key is scaffolded and its members popped up, with a ' : ' value separator added. Right-click → 'Fill all enum keys' lays down an entry for every value.",
		"var loot: Dictionary[Quality, int] = {\n    Quality.   # Common, Rare, …  →  Quality.Common : "))
	e.append(DocEntry.new(AUTOCOMPLETE, "String-enum arguments",
		"A parameter bound to a string-enum (by name, or a '## @strenum' hint) drives call-site completion of that enum's members; passing the wrong enum (or a non-member) is flagged.",
		"set_quality(   →   Enums.Quality.Common · Rare · …"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Signature help",
		"While the caret is inside a call to a GDScript function, a floating hint shows the parameter list and highlights the current argument.",
		"move(  →  move(target: Vector2, speed: float)"))
	e.append(DocEntry.new(AUTOCOMPLETE, "Inlay type hints",
		"An inferred declaration ('var x :=' / 'const') shows its resolved type faintly at the end of the line, without changing the text.",
		"var hp := 100        100  : int\nvar pos := Vector2()  Vector2()  : Vector2"))

	e.append(DocEntry.new(MATCH, "Case suggestions",
		"Inside 'match <subject>:' where the subject is an enum, every enum entry is offered (fully qualified) as a case.",
		"match dir:\n    Direction.   # NORTH, SOUTH, EAST, WEST"))
	e.append(DocEntry.new(MATCH, "Fill all cases",
		"Ctrl+. on a 'match <enum>:' block generates a pass-bodied branch for every value not already present.",
		"match dir:        # Ctrl+.  →\n    Direction.NORTH:\n        pass\n    Direction.SOUTH:\n        pass"))

	e.append(DocEntry.new(QUICK_FIX, "String → StringName",
		"A string dictionary key / name argument becomes a StringName.",
		"d[\"hp\"]   →   d[&\"hp\"]"))
	e.append(DocEntry.new(QUICK_FIX, "Signal → direct call",
		"A by-name signal call is rewritten to the direct Godot 4 form.",
		"connect(\"pressed\", cb)   →   pressed.connect(cb)\nemit_signal(\"hit\", n)    →   hit.emit(n)"))
	e.append(DocEntry.new(QUICK_FIX, "Type an untyped declaration",
		"An untyped var/const offers both ':=' inference and an explicit type (a menu appears when several fixes apply).",
		"var x = 5   →   var x := 5   |   var x: int = 5"))

	e.append(DocEntry.new(DIAGNOSTICS, "Live error checking",
		"Parse errors are highlighted in the line (red tint + gutter dot + hover message) and listed in the Problems panel.",
		"var x: int =   # error: expected expression"))
	e.append(DocEntry.new(DIAGNOSTICS, "Lint warnings",
		"Project-rule violations are flagged yellow as you type: Variant types, string keys, untyped decls, by-name signals, missing return types.",
		"var data := cfg.get(\"k\")   # ':=' on .get() infers Variant"))
	e.append(DocEntry.new(DIAGNOSTICS, "Problems panel",
		"Toggle the docked problems list with Ctrl+Shift+M; double-click a row to jump to it.",
		"Ctrl+Shift+M"))
	e.append(DocEntry.new(DIAGNOSTICS, "Shadowed engine names",
		"A var/const/parameter/for-var whose name collides with a base-class member or a global identifier is raised to a red error (Godot only warns). Toggle in settings.",
		"var scale := 2   # 'scale' shadows Node2D.scale → error"))
	e.append(DocEntry.new(DIAGNOSTICS, "Scan whole project",
		"Ctrl+Shift+B lints every project script and compiles each for errors, filling the Problems panel.",
		"Ctrl+Shift+B"))

	e.append(DocEntry.new(NAVIGATION, "Go to definition",
		"F12 jumps to the declaration of the symbol under the caret (opening its file if needed).",
		"F12"))
	e.append(DocEntry.new(NAVIGATION, "Engine class docs",
		"F12 on a Godot type/member with no project source opens a read-only rich-text documentation tab — full prose from the bundled Godot reference. Works for engine classes, builtin types (String, Vector2…) and globals (print, sin).",
		"F12 on  String  →  documentation tab"))
	e.append(DocEntry.new(NAVIGATION, "Ctrl-click go to definition",
		"Hold Ctrl and the identifier under the cursor underlines if it has a target; clicking it jumps there — the mouse equivalent of F12.",
		"Ctrl+hover  velocity  →  underline   ·   Ctrl+click → declaration"))
	e.append(DocEntry.new(NAVIGATION, "Hover documentation",
		"Hovering an engine symbol shows a floating card: its kind, declaring class, full signature and the documentation prose (offline).",
		"hover  s.capitalize  →  method · Changes the appearance…"))
	e.append(DocEntry.new(NAVIGATION, "Hover type card",
		"Hovering a local var/const/parameter — or a project member — shows its resolved type, plus any '##' doc-comment prose above its declaration.",
		"hover  velocity  →  Vector2   ·   hover  myPawn.health  →  int"))
	e.append(DocEntry.new(NAVIGATION, "Find / replace",
		"Ctrl+F opens find & replace in the active tab (match-case and whole-word toggles).",
		"Ctrl+F"))
	e.append(DocEntry.new(NAVIGATION, "Find in project",
		"Ctrl+Shift+F searches every project script; results group by file.",
		"Ctrl+Shift+F"))
	e.append(DocEntry.new(NAVIGATION, "Rename symbol",
		"F2 renames a class_name across the whole project, or any other symbol within the current file.",
		"F2"))
	e.append(DocEntry.new(NAVIGATION, "Navigate back / forward",
		"After a jump (go-to-definition, a search result…) Alt+Left returns to where you were; Alt+Right replays the jump. Both rebindable in settings.",
		"Alt+Left  /  Alt+Right"))

	e.append(DocEntry.new(TRAITS, "Import a trait",
		"Type '#t' on a new line to pick a trait; it expands into a read-only mirror of the trait's code.",
		"#t Damageable   →   #region @trait Damageable (from res://…)\n    …mirrored code…\n#endregion"))
	e.append(DocEntry.new(TRAITS, "Synced mirrors",
		"A trait is defined once in '#region @trait Name'. Editing and saving the definition re-syncs every mirror project-wide.",
		"#region @trait Damageable\nvar health: int = 100\n#endregion"))
	e.append(DocEntry.new(TRAITS, "Collision check",
		"If a mirrored member collides with one of the host's own members, it's flagged as a warning.",
		"var health: int     # host\n…\nvar health: int     # from trait → collides"))

	e.append(DocEntry.new(TYPING, "Postfix templates",
		"Type '<expr>.if' (also .for/.while/.var/.not/.return/.match/.print/.notnull) and pick the postfix option to wrap the whole expression into that statement. Only on a statement-start expression.",
		"velocity.length().if   →   if velocity.length():\nenemies.for            →   for item in enemies:"))
	e.append(DocEntry.new(TYPING, "New-line keyword sugar",
		"On an empty line, a short prefix expands to the keyword you predictably want next (caret left where you keep typing).",
		"v    →   var \nf    →   func () -> void:\nret  →   return "))
	e.append(DocEntry.new(TYPING, "Typed return value",
		"Inside a function with a return type, 'ret' on a blank line expands to a 'return' seeded with that type's default value instead of a bare return.",
		"func score() -> int:\n    ret   →   return 0"))
	e.append(DocEntry.new(TYPING, "One-line returning func",
		"Typing '=>' at the end of a signature turns it into a one-line 'return'.",
		"func square(x) =>   →   func square(x): return "))
	e.append(DocEntry.new(TYPING, "Return-type picker",
		"Right-click a function's '-> Type' token for a types-only menu (void, builtins, file enums, project classes, string-enums); picking one swaps the type and seeds a 'return <default>' when the body has none. The list is customizable in settings.",
		"func score() -> void:   →  (pick int)  →  func score() -> int:\n                                            return 0"))
	e.append(DocEntry.new(TYPING, "Auto type-by-value",
		"On leaving the line, an untyped/inferred var is rewritten to an explicit type from its value.",
		"var v := Vector2(1, 2)   →   var v: Vector2 = Vector2(1, 2)"))
	e.append(DocEntry.new(TYPING, "Vector abbreviations",
		"'v2' + space → Vector2, 'v2i' → Vector2i (only as a standalone, non-naming token).",
		"v2    →   Vector2\nv2i   →   Vector2i"))
	e.append(DocEntry.new(TYPING, "String enums",
		"'strenum Name: a, b, c' expands to a class_name holding prefixed StringName consts.",
		"strenum Direction: north, south\n→ const north: StringName = &\"direction_north\""))
	e.append(DocEntry.new(TYPING, "Enum ⇄ string-enum convert",
		"Right-click an 'enum Name { … }' to rewrite it as a 'strenum', or a 'strenum' line back to a real 'enum'.",
		"enum Direction { NORTH, SOUTH }   ⇄   strenum Direction: north, south"))
	e.append(DocEntry.new(TYPING, "StringName const value",
		"A value-less 'const NAME : StringName' is filled in on a second space, with a literal prefixed by the file's class_name.",
		"# inside class_name Pawn\nconst edible : StringName  →  const edible : StringName = &\"pawn_edible\""))
	e.append(DocEntry.new(TYPING, "StringName by default",
		"String literals are StringNames by default: any var/const declaration (untyped, ':=', or ': StringName') gets the & inserted as you close the quote. The only way to a plain String is right-click → Convert to String.",
		"var x = \"edible\"   →   var x = &\"edible\"   (auto-typed: var x: StringName = &\"edible\")"))
	e.append(DocEntry.new(TYPING, "Convert to String",
		"Right-click a StringName declaration line → Convert to String. Strips the & and pins an explicit ': String' so it won't be re-promoted. (Reverse offered on a String line.)",
		"var x: StringName = &\"edible\"   →   var x: String = \"edible\""))
	e.append(DocEntry.new(TYPING, "Apostrophe → double-quote",
		"The bare apostrophe key always types a double-quote (no Shift needed) since this project's strings are always written with \".",
		"'   →   \" (auto-paired: \"\" with the caret between)"))
	e.append(DocEntry.new(TYPING, "Auto spacing",
		"After typing settles, assignment '=' and 'name: type' are normalized (comparison / ':=' / '=>' left alone).",
		"var x=5   →   var x = 5"))

	e.append(DocEntry.new(EDITOR, "Auto-save",
		"Modified documents are written to disk ~1.5s after the last edit.",
		"(automatic)"))
	e.append(DocEntry.new(EDITOR, "Preview tabs",
		"Single-click a file opens it in one reusable preview tab; double / middle-click opens a permanent tab.",
		"click = preview   ·   double-click = keep"))
	e.append(DocEntry.new(EDITOR, "Reopen closed tab",
		"Ctrl+Shift+T reopens the most recently closed tab (repeat to walk further back).",
		"Ctrl+Shift+T"))
	e.append(DocEntry.new(EDITOR, "Toggle comment",
		"Ctrl+/ comments or uncomments the selection (or current line). A double-tap of Ctrl does the same; a gutter affordance appears on the focused line.",
		"Ctrl+/   ·   Ctrl Ctrl"))
	e.append(DocEntry.new(EDITOR, "Move line up / down",
		"Alt+Up / Alt+Down moves the current line — or the whole selected block — one row up or down, swapping it with the neighbour; the selection follows. Both rebindable in settings.",
		"Alt+Up  /  Alt+Down"))
	e.append(DocEntry.new(EDITOR, "Split editor groups",
		"Drag a tab onto the centre of another panel to move it there, or onto an edge to split that panel — work in side-by-side or stacked groups. The split layout is restored next session.",
		"drag tab → left/right edge = split  ·  centre = move"))
	e.append(DocEntry.new(EDITOR, "File explorer",
		"The project tree opens files and offers right-click new / rename / delete; a file's class_name colour tints its row and tab.",
		"right-click a file → New · Rename · Delete"))
	e.append(DocEntry.new(EDITOR, "Doc-comment preview",
		"'##' doc comments render as rich text inline (links, code, lists) when they aren't the line you're editing.",
		"## Returns the [b]clamped[/b] value.   →   styled inline"))
	e.append(DocEntry.new(EDITOR, "Syntax colours",
		"Settings lets you recolour each syntax token (keywords, types, strings…); changes apply live and persist.",
		"Settings → syntax colours"))
	e.append(DocEntry.new(EDITOR, "Settings & shortcuts",
		"Ctrl+, opens settings: toggle features, set font/tab size, and rebind any of these shortcuts.",
		"Ctrl+,"))
	e.append(DocEntry.new(EDITOR, "This docs panel",
		"Alt+Home shows this panel; Esc hides it. Use the header buttons to dock it right or down and work alongside your tabs.",
		"Alt+Home / Esc"))

	return e
