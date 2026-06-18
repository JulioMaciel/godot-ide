class_name EditorGroupTree
extends Node
## Owns the split layout: a binary tree of nested H/V SplitContainers with EditorGroup leaves, all
## living inside a single holder Control the shell mounts once. The shell creates/splits groups through
## here and wires each via `group_created`. One document lives in exactly one group (move semantics).

signal group_created(group: EditorGroup)

var _holder: Control
var _groups: Array[EditorGroup] = []

func _init() -> void:
	_holder = Control.new()
	_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL

## The Control the shell mounts in the dock host; the current root group/split lives inside it.
func holder() -> Control:
	return _holder

## Builds the first (root) group.
func create_root() -> EditorGroup:
	var group := _new_group()
	_holder.add_child(group)
	_fill(group)
	return group

func group_count() -> int:
	return _groups.size()

func groups() -> Array[EditorGroup]:
	return _groups

func any_group() -> EditorGroup:
	return _groups[0] if not _groups.is_empty() else null

## The group currently showing `path`, or null.
func group_of(path: String) -> EditorGroup:
	for group in _groups:
		if group.has(path):
			return group
	return null

func has_path(path: String) -> bool:
	return group_of(path) != null

## Splits `group` into a SplitContainer holding it plus a fresh sibling group; `use_hsplit` true gives
## a side-by-side (vertical divider) split, `after` puts the new group on the right/bottom. Returns it.
func split(group: EditorGroup, use_hsplit: bool, after: bool) -> EditorGroup:
	var parent := group.get_parent()
	var index := group.get_index()
	var container: SplitContainer = HSplitContainer.new() if use_hsplit else VSplitContainer.new()
	_fill(container)
	parent.remove_child(group)
	var new_group := _new_group()
	if after:
		container.add_child(group)
		container.add_child(new_group)
	else:
		container.add_child(new_group)
		container.add_child(group)
	_fill(group)
	_fill(new_group)
	parent.add_child(container)
	parent.move_child(container, index)
	return new_group

## Collapses `group` (must be empty): promotes its sibling into the parent's slot, freeing the split.
## Never removes the last remaining group.
func remove(group: EditorGroup) -> void:
	if _groups.size() <= 1:
		return
	var parent := group.get_parent()
	_groups.erase(group)
	if parent is SplitContainer:
		var sibling: Control = null
		for child in parent.get_children():
			if child != group:
				sibling = child
		var grandparent := parent.get_parent()
		var index := parent.get_index()
		parent.remove_child(sibling)
		parent.remove_child(group)
		grandparent.remove_child(parent)
		grandparent.add_child(sibling)
		grandparent.move_child(sibling, index)
		_fill(sibling)
		parent.queue_free()
	else:
		parent.remove_child(group)
	group.queue_free()

func _new_group() -> EditorGroup:
	var group := EditorGroup.new()
	_groups.append(group)
	group_created.emit(group)
	return group

## Makes `control` fill its parent whether that parent is a Container (size flags) or a plain Control
## (anchors) — a node moves between both as the tree restructures.
func _fill(control: Control) -> void:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_EXPAND_FILL
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
