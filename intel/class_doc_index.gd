class_name ClassDocIndex
## Builds structured documentation for engine classes from ClassDB (available at runtime, no editor).
## Two entry points: `page(cls)` for the full reference (own + inherited members, attributed to their
## declaring class) and `member(cls, name)` for a single member's signature (the hover card). The
## runtime exposes structure only — there are no prose descriptions, so neither does this.

# Engine method-/property-/signal-dict keys (String, as returned by ClassDB).
const _K_NAME := "name"
const _K_USAGE := "usage"
const _K_TYPE := "type"
const _K_CLASS := "class_name"
const _K_RETURN := "return"
const _K_ARGS := "args"
const _K_FLAGS := "flags"

const _SKIP_USAGE := PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP | PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_INTERNAL

static var _page_cache: Dictionary[String, ClassDocPage] = {}

static func exists(cls: String) -> bool:
	return ClassDB.class_exists(cls)

## Ancestors of `cls` from its immediate parent up to Object (inclusive); [] for Object/unknown.
static func inheritance_chain(cls: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if not ClassDB.class_exists(cls):
		return out
	var current := ClassDB.get_parent_class(cls)
	while not current.is_empty():
		out.append(current)
		current = ClassDB.get_parent_class(current)
	return out

## The full reference for `cls`: its chain plus every member (cls's own first, then each ancestor's
## own, in chain order), each tagged with the class that declares it. Cached per class.
static func page(cls: String) -> ClassDocPage:
	if _page_cache.has(cls):
		return _page_cache[cls]
	var p := ClassDocPage.new()
	p.cls = cls
	if ClassDB.class_exists(cls):
		p.chain = inheritance_chain(cls)
		var owners: PackedStringArray = [cls]
		owners.append_array(p.chain)
		for owner in owners:
			_collect_properties(owner, p.members)
			_collect_methods(owner, p.members)
			_collect_signals(owner, p.members)
			_collect_enums(owner, p.members)
			_collect_constants(owner, p.members)
	_page_cache[cls] = p
	return p

## The single member `name` reachable from `cls` (walking up the chain), or null. Priority:
## property, method, signal, enum, constant. Used by the hover signature card + F12 scroll.
static func member(cls: String, name: String) -> ClassMemberDoc:
	var owners: PackedStringArray = [cls]
	owners.append_array(inheritance_chain(cls))
	for owner in owners:
		var found := _member_in(owner, name)
		if found != null:
			return found
	return null

## The class in `cls`'s chain that declares `name`, or "" — lets the resolver point F12/the card
## at the real declarer rather than a project subclass.
static func declaring_class(cls: String, name: String) -> String:
	var doc := member(cls, name)
	return doc.declared_in if doc != null else ""

# --- Single-member lookup (one class's own members) -------------------------

static func _member_in(owner: String, name: String) -> ClassMemberDoc:
	if ClassDB.class_has_method(owner, name, true):
		for method in ClassDB.class_get_method_list(owner, true):
			if String(method[_K_NAME]) == name:
				return _method_doc(owner, method)
	for property in ClassDB.class_get_property_list(owner, true):
		if String(property[_K_NAME]) == name and not (int(property[_K_USAGE]) & _SKIP_USAGE):
			return _property_doc(owner, property)
	if ClassDB.class_has_signal(owner, name):
		for sig in ClassDB.class_get_signal_list(owner, true):
			if String(sig[_K_NAME]) == name:
				return _signal_doc(owner, sig)
	for enum_name in ClassDB.class_get_enum_list(owner, true):
		if enum_name == name:
			return _enum_doc(owner, enum_name)
	if ClassDB.class_has_integer_constant(owner, name):
		return _constant_doc(owner, name)
	return null

# --- Per-kind collectors (own members of one class) -------------------------

static func _collect_methods(owner: String, out: Array[ClassMemberDoc]) -> void:
	for method in ClassDB.class_get_method_list(owner, true):
		var name_str: String = method[_K_NAME]
		if name_str.begins_with("_"):
			continue  # virtual / private engine methods
		out.append(_method_doc(owner, method))

static func _collect_properties(owner: String, out: Array[ClassMemberDoc]) -> void:
	for property in ClassDB.class_get_property_list(owner, true):
		var usage: int = property[_K_USAGE]
		if usage & _SKIP_USAGE:
			continue
		var name_str: String = property[_K_NAME]
		if name_str.begins_with("_") or name_str.contains("/"):
			continue
		out.append(_property_doc(owner, property))

static func _collect_signals(owner: String, out: Array[ClassMemberDoc]) -> void:
	for sig in ClassDB.class_get_signal_list(owner, true):
		out.append(_signal_doc(owner, sig))

static func _collect_enums(owner: String, out: Array[ClassMemberDoc]) -> void:
	for enum_name in ClassDB.class_get_enum_list(owner, true):
		out.append(_enum_doc(owner, enum_name))

static func _collect_constants(owner: String, out: Array[ClassMemberDoc]) -> void:
	# Constants that belong to an enum are listed under that enum, not as bare constants.
	var enum_members: Dictionary[String, bool] = {}
	for enum_name in ClassDB.class_get_enum_list(owner, true):
		for c in ClassDB.class_get_enum_constants(owner, enum_name, true):
			enum_members[c] = true
	for constant in ClassDB.class_get_integer_constant_list(owner, true):
		if enum_members.has(constant):
			continue
		out.append(_constant_doc(owner, constant))

# --- Descriptor builders ----------------------------------------------------

static func _method_doc(owner: String, method: Dictionary) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = ClassMemberDoc.Kind.METHOD
	d.member_name = method[_K_NAME]
	d.declared_in = owner
	var flags: int = method[_K_FLAGS]
	d.is_static = bool(flags & METHOD_FLAG_STATIC)
	var args := PackedStringArray()
	for arg in method[_K_ARGS]:
		var arg_name: String = arg[_K_NAME]
		var arg_type := VariantTypeNames.of(arg[_K_TYPE], String(arg[_K_CLASS]))
		args.append("%s: %s" % [arg_name, arg_type] if not arg_type.is_empty() else arg_name)
	if flags & METHOD_FLAG_VARARG:
		args.append("...")
	var ret_info: Dictionary = method[_K_RETURN]
	d.type_name = VariantTypeNames.of(ret_info[_K_TYPE], String(ret_info[_K_CLASS]))
	d.signature = "(%s)" % ", ".join(args)
	if not d.type_name.is_empty():
		d.signature += " -> " + d.type_name
	return d

static func _property_doc(owner: String, property: Dictionary) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = ClassMemberDoc.Kind.PROPERTY
	d.member_name = property[_K_NAME]
	d.declared_in = owner
	d.type_name = VariantTypeNames.of(property[_K_TYPE], String(property[_K_CLASS]))
	d.signature = ": " + (d.type_name if not d.type_name.is_empty() else "Variant")
	return d

static func _signal_doc(owner: String, sig: Dictionary) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = ClassMemberDoc.Kind.SIGNAL
	d.member_name = sig[_K_NAME]
	d.declared_in = owner
	var args := PackedStringArray()
	for arg in sig[_K_ARGS]:
		var arg_name: String = arg[_K_NAME]
		var arg_type := VariantTypeNames.of(arg[_K_TYPE], String(arg[_K_CLASS]))
		args.append("%s: %s" % [arg_name, arg_type] if not arg_type.is_empty() else arg_name)
	d.signature = "(%s)" % ", ".join(args)
	return d

static func _constant_doc(owner: String, constant: String) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = ClassMemberDoc.Kind.CONSTANT
	d.member_name = constant
	d.declared_in = owner
	d.signature = " = %d" % ClassDB.class_get_integer_constant(owner, constant)
	return d

static func _enum_doc(owner: String, enum_name: String) -> ClassMemberDoc:
	var d := ClassMemberDoc.new()
	d.kind = ClassMemberDoc.Kind.ENUM
	d.member_name = enum_name
	d.declared_in = owner
	var values := ClassDB.class_get_enum_constants(owner, enum_name, true)
	d.signature = " { %s }" % ", ".join(values)
	return d
