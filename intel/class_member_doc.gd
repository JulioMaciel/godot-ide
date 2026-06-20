class_name ClassMemberDoc
extends RefCounted
## One documented member of an engine class/builtin/global, parsed from the bundled Godot doc XML.
## Pure data: kind, name, the declaration tail (`signature`), the declaring class, the value/return
## type, and the raw doc-BBCode `description` (converted to RichTextLabel markup at render time).

enum Kind { METHOD, PROPERTY, SIGNAL, CONSTANT, ENUM }

var kind: Kind
var member_name: String
## The part of the declaration after the name: methods `(args) -> Ret`, properties `: Type`,
## signals `(args)`, constants ` = value`, enums ` { A, B, C }`.
var signature: String
## The class in the inheritance chain that actually declares this member.
var declared_in: String
## Return type (methods) / value type (properties); "" for the rest.
var type_name: String
var is_static: bool
## Raw Godot doc markup (BBCode-ish); "" when undocumented. Convert via DocMarkup before display.
var description: String

func kind_label() -> String:
	match kind:
		Kind.METHOD: return "method"
		Kind.PROPERTY: return "property"
		Kind.SIGNAL: return "signal"
		Kind.CONSTANT: return "constant"
		Kind.ENUM: return "enum"
		_: return ""

## The full GDScript-ish declaration line — `var x: T`, `func f(...) -> R`, `signal s(...)`,
## `const K = n`, `enum E { … }`. Single source of truth, shared by the doc page + hover card.
func declaration_line() -> String:
	match kind:
		Kind.METHOD: return "%sfunc %s%s" % ["static " if is_static else "", member_name, signature]
		Kind.PROPERTY: return "var %s%s" % [member_name, signature]
		Kind.SIGNAL: return "signal %s%s" % [member_name, signature]
		Kind.CONSTANT: return "const %s%s" % [member_name, signature]
		Kind.ENUM: return "enum %s%s" % [member_name, signature]
		_: return member_name
