class_name ClassDocPage
extends RefCounted
## The structured reference for one engine class: its name, its inheritance chain (immediate
## parent up to Object), and every member (own + inherited, each tagged with `declared_in`).
## Pure data — ClassDocIndex builds it, ClassDocText renders it into the read-only doc tab.

var cls: String
## Ancestors from the immediate parent up to (and including) Object, e.g. Sprite2D -> [Node2D,
## CanvasItem, Node, Object]. Empty for Object itself.
var chain: PackedStringArray
var members: Array[ClassMemberDoc] = []

func members_of_kind(kind: ClassMemberDoc.Kind) -> Array[ClassMemberDoc]:
	var out: Array[ClassMemberDoc] = []
	for m in members:
		if m.kind == kind:
			out.append(m)
	return out
