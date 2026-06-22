extends "res://tests/framework/test_case.gd"
## Covers LineMover — the pure block line-move logic (Alt+Up / Alt+Down) shared with the editor view.

func _lines() -> PackedStringArray:
	return PackedStringArray(["a", "b", "c", "d"])

func test_move_single_line_up_swaps_with_line_above() -> void:
	var r := LineMover.move(_lines(), 2, 2, LineMover.UP)
	assert_eq(r.lines, PackedStringArray(["a", "c", "b", "d"]))
	assert_eq(r.from, 1)
	assert_eq(r.to, 1)

func test_move_single_line_down_swaps_with_line_below() -> void:
	var r := LineMover.move(_lines(), 1, 1, LineMover.DOWN)
	assert_eq(r.lines, PackedStringArray(["a", "c", "b", "d"]))
	assert_eq(r.from, 2)
	assert_eq(r.to, 2)

func test_move_block_up_keeps_block_order() -> void:
	var r := LineMover.move(_lines(), 1, 2, LineMover.UP)  # move [b, c] up
	assert_eq(r.lines, PackedStringArray(["b", "c", "a", "d"]))
	assert_eq(r.from, 0)
	assert_eq(r.to, 1)

func test_move_block_down_keeps_block_order() -> void:
	var r := LineMover.move(_lines(), 1, 2, LineMover.DOWN)  # move [b, c] down
	assert_eq(r.lines, PackedStringArray(["a", "d", "b", "c"]))
	assert_eq(r.from, 2)
	assert_eq(r.to, 3)

func test_move_up_at_top_is_noop() -> void:
	assert_true(LineMover.move(_lines(), 0, 0, LineMover.UP).is_empty())
	assert_true(LineMover.move(_lines(), 0, 1, LineMover.UP).is_empty())  # block already at top

func test_move_down_at_bottom_is_noop() -> void:
	assert_true(LineMover.move(_lines(), 3, 3, LineMover.DOWN).is_empty())
	assert_true(LineMover.move(_lines(), 2, 3, LineMover.DOWN).is_empty())  # block already at bottom

func test_invalid_range_returns_empty() -> void:
	assert_true(LineMover.move(_lines(), -1, 0, LineMover.UP).is_empty())
	assert_true(LineMover.move(_lines(), 0, 4, LineMover.DOWN).is_empty())  # to past end
	assert_true(LineMover.move(_lines(), 2, 1, LineMover.UP).is_empty())    # from > to

func test_round_trip_down_then_up_restores_order() -> void:
	var down := LineMover.move(_lines(), 1, 1, LineMover.DOWN)
	var back := LineMover.move(down.lines, down.from, down.to, LineMover.UP)
	assert_eq(back.lines, _lines())
