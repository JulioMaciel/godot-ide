class_name StringNameConstExpander
## Pure: a value-less `const NAME : StringName` declaration, completed with a project-convention
## literal `&"<class>_<name>"` (snake_cased, matches the BodyPart/strenum convention). Triggered
## by typing a second space right after the type at the call site (`CodeEditorView`).

static var _re_decl := RegEx.create_from_string("^\\s*const\\s+([A-Za-z_]\\w*)\\s*:\\s*StringName\\s*$")

## The constant's name if `line` is a value-less `const NAME : StringName` declaration, else "".
static func match_declaration(line: String) -> String:
	var m := _re_decl.search(line)
	return m.get_string(1) if m != null else ""

## The literal's text (without `&"…"`): `<class_name>_<const_name>`, both snake_cased & lowercase.
static func value_literal(class_name_str: String, const_name: String) -> String:
	return "%s_%s" % [class_name_str.to_snake_case(), const_name.to_snake_case()]
