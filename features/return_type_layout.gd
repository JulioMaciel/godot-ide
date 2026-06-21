class_name ReturnTypeLayout
## Pure: the user-customizable ordering/grouping of the return-type picker. A layout is an ordered
## Array whose entries are either a **leaf token** (String) or a **group** (Dictionary). Leaf tokens
## are a static type ("int", "void", "Vector2") or a category placeholder ("@enums" / "@classes" /
## "@strenums") that expands to live items at show time. A group {group, items} is one level deep
## (no nested groups) and renders as a submenu. This class owns the model + edit ops + JSON
## (de)serialisation; persistence lives in ReturnTypeLayoutStore, rendering in ReturnTypeCatalog.

const PH_ENUMS := "@enums"
const PH_CLASSES := "@classes"
const PH_STRENUMS := "@strenums"
const PLACEHOLDERS: PackedStringArray = [PH_ENUMS, PH_CLASSES, PH_STRENUMS]

const _K_GROUP := "group"
const _K_ITEMS := "items"

## The out-of-the-box layout: void → builtins (minus Variant) → the three category placeholders.
## Expands to exactly the historical flat order, so default behaviour is unchanged.
static func default_layout() -> Array:
	var out: Array = ["void"]
	for builtin in GdScriptLexicon.BUILTIN_TYPES:
		if builtin != "Variant":
			out.append(builtin)
	out.append(PH_ENUMS)
	out.append(PH_CLASSES)
	out.append(PH_STRENUMS)
	return out

# --- Predicates / accessors -------------------------------------------------

static func is_group(entry: Variant) -> bool:
	return entry is Dictionary

static func is_placeholder(token: String) -> bool:
	return token in PLACEHOLDERS

static func make_group(name: String, items: Array) -> Dictionary:
	return {group = name, items = items}

static func group_name(entry: Dictionary) -> String:
	return entry.get(_K_GROUP, "")

static func group_items(entry: Dictionary) -> Array:
	return entry.get(_K_ITEMS, [])

## A human-readable label for a leaf token (placeholders get a friendly category name).
static func display_label(token: String) -> String:
	match token:
		PH_ENUMS: return "Enums (file)"
		PH_CLASSES: return "Project classes"
		PH_STRENUMS: return "Strenums"
		_: return token

# --- Serialisation ----------------------------------------------------------

static func to_json(layout: Array) -> String:
	return JSON.stringify(layout)

## Decodes a stored layout, validating shape; an empty/invalid string (or one that yields nothing
## usable) falls back to the default so the picker is never broken by a bad config.
static func from_json(text: String) -> Array:
	if text.strip_edges().is_empty():
		return default_layout()
	var json := JSON.new()  # instance parse() returns an error code without logging to stderr
	if json.parse(text) != OK or not (json.data is Array):
		return default_layout()
	var parsed: Array = json.data
	var out: Array = []
	for entry: Variant in parsed:
		if entry is String:
			out.append(entry)
		elif entry is Dictionary and entry.has(_K_GROUP) and entry.has(_K_ITEMS):
			var name: Variant = entry[_K_GROUP]
			var items_raw: Variant = entry[_K_ITEMS]
			if name is String and items_raw is Array:
				var items: Array = []
				for it: Variant in items_raw:
					if it is String:
						items.append(it)
				out.append(make_group(name, items))
	return out if not out.is_empty() else default_layout()

# --- Edit operations (pure: return a new layout, never mutate the input) -----

## Swaps the entry at `path` with its sibling in `dir` (-1 up / +1 down). `path` is [i] for a
## top-level entry or [gi, ii] for an item inside the group at top index gi.
static func move(layout: Array, path: Array, dir: int) -> Array:
	var out := layout.duplicate(true)
	if path.size() == 1:
		_swap(out, path[0], path[0] + dir)
	elif path.size() == 2 and _is_group_at(out, path[0]):
		_swap(out[path[0]][_K_ITEMS], path[1], path[1] + dir)
	return out

## Removes the entry at `path`. Removing a group un-nests its items back to top level (so the user
## doesn't lose types), in the group's place.
static func remove(layout: Array, path: Array) -> Array:
	var out := layout.duplicate(true)
	if path.size() == 1:
		var i: int = path[0]
		if i < 0 or i >= out.size():
			return out
		if out[i] is Dictionary:
			var items: Array = group_items(out[i])
			out.remove_at(i)
			for k in items.size():
				out.insert(i + k, items[k])
		else:
			out.remove_at(i)
	elif path.size() == 2 and _is_group_at(out, path[0]):
		var items: Array = out[path[0]][_K_ITEMS]
		if path[1] >= 0 and path[1] < items.size():
			items.remove_at(path[1])
	return out

## Appends a leaf token at top level (no-op if already present anywhere).
static func add_type(layout: Array, token: String) -> Array:
	var out := layout.duplicate(true)
	if not _present(out).has(token):
		out.append(token)
	return out

## Appends a new empty group.
static func new_group(layout: Array, name: String) -> Array:
	var out := layout.duplicate(true)
	out.append(make_group(name, []))
	return out

## Moves the top-level leaf at `top_i` into the group at `group_i` (appended to its items).
static func move_into_group(layout: Array, top_i: int, group_i: int) -> Array:
	var out := layout.duplicate(true)
	if top_i < 0 or top_i >= out.size() or not (out[top_i] is String):
		return out
	if not _is_group_at(out, group_i):
		return out
	var token: String = out[top_i]
	out.remove_at(top_i)
	var gi := group_i - 1 if top_i < group_i else group_i  # shift if the leaf preceded the group
	out[gi][_K_ITEMS].append(token)
	return out

## Moves group `gi`'s item `ii` back to top level, inserted right after its group.
static func move_out(layout: Array, gi: int, ii: int) -> Array:
	var out := layout.duplicate(true)
	if not _is_group_at(out, gi):
		return out
	var items: Array = out[gi][_K_ITEMS]
	if ii < 0 or ii >= items.size():
		return out
	var token: String = items[ii]
	items.remove_at(ii)
	out.insert(gi + 1, token)
	return out

static func rename_group(layout: Array, gi: int, name: String) -> Array:
	var out := layout.duplicate(true)
	if _is_group_at(out, gi):
		out[gi][_K_GROUP] = name
	return out

## The static tokens (void + builtins minus Variant + the three placeholders) not yet present in the
## layout — feeds the dialog's "Add type" menu.
static func available_types(layout: Array) -> PackedStringArray:
	var present := _present(layout)
	var out := PackedStringArray()
	for token in _universe():
		if not present.has(token):
			out.append(token)
	return out

# --- Internals --------------------------------------------------------------

static func _universe() -> PackedStringArray:
	var out := PackedStringArray(["void"])
	for builtin in GdScriptLexicon.BUILTIN_TYPES:
		if builtin != "Variant":
			out.append(builtin)
	out.append_array(PLACEHOLDERS)
	return out

## Set (Dictionary) of every leaf token present, top-level or nested.
static func _present(layout: Array) -> Dictionary:
	var seen: Dictionary = {}
	for entry: Variant in layout:
		if entry is String:
			seen[entry] = true
		elif entry is Dictionary:
			for it: String in group_items(entry):
				seen[it] = true
	return seen

static func _is_group_at(layout: Array, i: int) -> bool:
	return i >= 0 and i < layout.size() and layout[i] is Dictionary

static func _swap(arr: Array, a: int, b: int) -> void:
	if a >= 0 and a < arr.size() and b >= 0 and b < arr.size():
		var tmp: Variant = arr[a]
		arr[a] = arr[b]
		arr[b] = tmp
