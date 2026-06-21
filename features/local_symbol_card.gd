class_name LocalSymbolCard
## Formats a resolved project value-symbol (a local var / const / parameter) into the BBCode shown in
## the hover panel — the "type of the symbol under the mouse" card other IDEs show on hover. Pure/static;
## sibling to SymbolCard (which renders engine-doc symbols). Mirrors the editor palette (ThemeProvider).

const _VALUE_LIMIT := 80  # keep a const's inlined value compact

## Renders {name, kind, type, value, owner} → BBCode. `type` may be "" (undeclared/uninferrable),
## `value` "" (only constants carry one), and `owner` "" (a bare local; a member prefixes `Owner.`).
## Returns "" when there's no name (nothing to show).
static func render(symbol: Dictionary) -> String:
	var name := String(symbol.get("name", ""))
	if name.is_empty():
		return ""
	var kind := String(symbol.get("kind", "variable"))
	var type := String(symbol.get("type", ""))
	var value := String(symbol.get("value", ""))
	var owner := String(symbol.get("owner", ""))
	var qualified := name if owner.is_empty() else "[color=#%s]%s[/color].%s" % [_hex(ThemeProvider.TYPE), owner, name]
	var head := "[b][color=#%s]%s[/color][/b]" % [_hex(_name_color(kind)), qualified]
	if not type.is_empty():
		head += " [color=#%s]:[/color] [color=#%s]%s[/color]" % [
			_hex(ThemeProvider.FG_DIM), _hex(ThemeProvider.TYPE), type]
	if not value.is_empty():
		head += " [color=#%s]=[/color] [code]%s[/code]" % [_hex(ThemeProvider.FG_DIM), _trim(value)]
	var kind_line := "[color=#%s]%s[/color]" % [_hex(ThemeProvider.FG_DIM), kind]
	return head + "\n" + kind_line

static func _trim(value: String) -> String:
	if value.length() > _VALUE_LIMIT:
		return value.substr(0, _VALUE_LIMIT).rstrip(" ") + "…"
	return value

static func _name_color(kind: String) -> Color:
	match kind:
		"constant": return ThemeProvider.CONSTANT
		_: return ThemeProvider.MEMBER

static func _hex(c: Color) -> String:
	return c.to_html(false)
