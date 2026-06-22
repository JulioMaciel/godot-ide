class_name SignatureLabel
## Formats a signature descriptor {name, params: [{name, type}], return_type, active} into the BBCode
## shown in the signature-help popup. The active parameter is bold + full-contrast; the rest are dimmed.
## Pure/static; mirrors the editor palette (ThemeProvider). Sibling to SymbolCard / LocalSymbolCard.

static func render(sig: Dictionary) -> String:
	var name := String(sig.get("name", ""))
	var params: Array = sig.get("params", [])
	var active := int(sig.get("active", 0))
	var return_type := String(sig.get("return_type", ""))
	var out := "[color=#%s]%s[/color][color=#%s]([/color]" % [
		_hex(ThemeProvider.FUNCTION), name, _hex(ThemeProvider.FG_DIM)]
	for idx in params.size():
		if idx > 0:
			out += "[color=#%s], [/color]" % _hex(ThemeProvider.FG_DIM)
		out += _param(params[idx], idx == active)
	out += "[color=#%s])[/color]" % _hex(ThemeProvider.FG_DIM)
	if not return_type.is_empty():
		out += " [color=#%s]->[/color] [color=#%s]%s[/color]" % [
			_hex(ThemeProvider.FG_DIM), _hex(ThemeProvider.TYPE), return_type]
	return out

static func _param(param: Dictionary, is_active: bool) -> String:
	var pname := String(param.get("name", ""))
	var ptype := String(param.get("type", ""))
	var text := pname if ptype.is_empty() else "%s: %s" % [pname, ptype]
	if is_active:
		return "[b][color=#%s]%s[/color][/b]" % [_hex(ThemeProvider.FG), text]
	return "[color=#%s]%s[/color]" % [_hex(ThemeProvider.FG_DIM), text]

static func _hex(c: Color) -> String:
	return c.to_html(false)
