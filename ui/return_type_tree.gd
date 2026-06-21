class_name ReturnTypeTree
extends Tree
## Tree subclass adding drag-and-drop reordering/grouping to the return-type layout editor. Godot's
## Tree has no drop signals, so this overrides the Control drag virtuals and re-emits one signal the
## dialog consumes (ui/return_type_list_dialog.gd) to run the actual layout edit. The
## position-resolving overrides are split from the pure dispatch (_can_drop_at / _drop_at) so tests
## can drive the logic directly — get_item_at_position/get_drop_section_at_position are unreliable
## headless (see CLAUDE.md drag & drop gotcha). _get_drag_data itself is similarly split from
## _collect_drag_paths: the engine asserts `gui_is_dragging()` before allowing set_drag_preview, so
## that call is only legal mid-drag — tests drive the path-gathering alone instead.

const _COL := 0

signal rows_dropped(from_paths: Array, to_path: Array, section: int)

func _get_drag_data(at_position: Vector2) -> Variant:
	var paths := _collect_drag_paths(at_position)
	if paths.is_empty():
		return null
	var preview := Label.new()
	preview.text = "1 type" if paths.size() == 1 else "%d types" % paths.size()
	set_drag_preview(preview)
	return {paths = paths}

## Every multi-selected row's metadata path, or (if none selected) the row under the cursor.
func _collect_drag_paths(at_position: Vector2) -> Array:
	var paths: Array = []
	var item := get_next_selected(null)
	while item != null:
		var path: Variant = item.get_metadata(_COL)
		if path is Array and not path.is_empty():
			paths.append(path)
		item = get_next_selected(item)
	if not paths.is_empty():
		return paths
	var hovered := get_item_at_position(at_position)
	if hovered == null:
		return []
	var p: Variant = hovered.get_metadata(_COL)
	return [p] if p is Array and not p.is_empty() else []

func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	return _can_drop_at(get_item_at_position(at_position), data)

func _drop_data(at_position: Vector2, data: Variant) -> void:
	_drop_at(get_item_at_position(at_position), data, get_drop_section_at_position(at_position))

func _can_drop_at(target: TreeItem, data: Variant) -> bool:
	return target != null and data is Dictionary and data.has("paths")

func _drop_at(target: TreeItem, data: Variant, section: int) -> void:
	if not _can_drop_at(target, data):
		return
	var to_path: Variant = target.get_metadata(_COL)
	if to_path is Array:
		rows_dropped.emit(data.paths, to_path, section)
