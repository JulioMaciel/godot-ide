class_name ClassDocPage
extends RefCounted
## The parsed documentation for one engine class / builtin type / global scope: its name, brief +
## full description (raw doc markup), immediate parent, the inheritance chain, and every member it
## declares. Pure data — DocXmlSource builds it from the bundled XML; DocPageRender renders it.

var cls: String
var brief: String       ## Raw doc markup (one-liner).
var description: String  ## Raw doc markup (full).
var inherits_parent: String  ## Immediate base class ("" for builtins / Object / globals).
## Ancestors from the immediate parent up to Object, e.g. Sprite2D -> [Node2D, CanvasItem, Node,
## Object]. Filled by DocXmlSource (walks each ancestor's `inherits`).
var chain: PackedStringArray
## Members declared by THIS class only (not inherited); inherited ones are gathered on demand.
var members: Array[ClassMemberDoc] = []

func members_of_kind(kind: ClassMemberDoc.Kind) -> Array[ClassMemberDoc]:
	var out: Array[ClassMemberDoc] = []
	for m in members:
		if m.kind == kind:
			out.append(m)
	return out

func find_member(name: String) -> ClassMemberDoc:
	for m in members:
		if m.member_name == name:
			return m
	return null
