class_name ClassMemberDoc
extends RefCounted
## One member of an engine class, as introspected from ClassDB. Pure data: the kind, the member
## name, the declaring class, and a `signature` tail (the part after the name) that the formatters
## compose into a full GDScript-ish line. No prose — the runtime exposes structure only, not docs.

enum Kind { METHOD, PROPERTY, SIGNAL, CONSTANT, ENUM }

var kind: Kind
var member_name: String
## The part of the declaration after the name: methods `(args) -> Ret`, properties `: Type`,
## signals `(args)`, constants ` = value`, enums ` { A, B, C }`.
var signature: String
## The class in the inheritance chain that actually declares this member.
var declared_in: String
## Return type (methods) / value type (properties); "" for the rest. Used by the hover card.
var type_name: String
var is_static: bool

func kind_label() -> String:
	match kind:
		Kind.METHOD: return "method"
		Kind.PROPERTY: return "property"
		Kind.SIGNAL: return "signal"
		Kind.CONSTANT: return "constant"
		Kind.ENUM: return "enum"
		_: return ""
