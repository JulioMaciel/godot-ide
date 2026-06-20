extends RefCounted
## Base class for every test suite. Suites `extends "res://tests/framework/test_case.gd"`
## (by path, NOT a class_name) so a fresh checkout runs with no editor pass — nothing here
## needs the global script class cache. Test methods are named `test_*`; the runner calls
## them with the lifecycle hooks below and reads `_failures` after each.
##
## Assertions record into `_failures` instead of aborting (GDScript has no try/catch), so one
## bad assert doesn't hide the rest of a test. Generic value params are intentionally untyped
## — a generic assertion lib can't pin a concrete type (the one deliberate exception to the
## project's no-Variant rule).

var _failures: Array[String] = []

# --- Lifecycle (override as needed) -----------------------------------------
func before() -> void: pass        # once, before the suite's tests
func after() -> void: pass         # once, after the suite's tests
func before_test() -> void: pass   # before each test_* method
func after_test() -> void: pass    # after each test_* method

# --- Assertions -------------------------------------------------------------
func fail(message: String) -> void:
	_failures.append(message)

func assert_true(value, message := "") -> void:
	if value != true:
		fail(_msg(message, "expected true, got %s" % [_s(value)]))

func assert_false(value, message := "") -> void:
	if value != false:
		fail(_msg(message, "expected false, got %s" % [_s(value)]))

func assert_eq(actual, expected, message := "") -> void:
	if not _eq(actual, expected):
		fail(_msg(message, "expected %s, got %s" % [_s(expected), _s(actual)]))

func assert_ne(actual, unexpected, message := "") -> void:
	if _eq(actual, unexpected):
		fail(_msg(message, "expected value != %s" % [_s(unexpected)]))

func assert_null(value, message := "") -> void:
	if value != null:
		fail(_msg(message, "expected null, got %s" % [_s(value)]))

func assert_not_null(value, message := "") -> void:
	if value == null:
		fail(_msg(message, "expected non-null"))

func assert_lt(a, b, message := "") -> void:
	if not (a < b):
		fail(_msg(message, "expected %s < %s" % [_s(a), _s(b)]))

func assert_gt(a, b, message := "") -> void:
	if not (a > b):
		fail(_msg(message, "expected %s > %s" % [_s(a), _s(b)]))

## String contains substring.
func assert_contains(text: String, sub: String, message := "") -> void:
	if not text.contains(sub):
		fail(_msg(message, "expected %s to contain %s" % [_s(text), _s(sub)]))

## Container (array/dict/packed) holds `element`.
func assert_has(container, element, message := "") -> void:
	if not container.has(element):
		fail(_msg(message, "expected %s to contain %s" % [_s(container), _s(element)]))

## Container holds every element of `elements`.
func assert_has_all(container, elements, message := "") -> void:
	for e in elements:
		if not container.has(e):
			fail(_msg(message, "expected %s to contain %s" % [_s(container), _s(e)]))
			return

func assert_size(container, expected_size: int, message := "") -> void:
	var actual: int = container.size()
	if actual != expected_size:
		fail(_msg(message, "expected size %d, got %d" % [expected_size, actual]))

func assert_empty(container, message := "") -> void:
	if not container.is_empty():
		fail(_msg(message, "expected empty, got %s" % [_s(container)]))

func assert_not_empty(container, message := "") -> void:
	if container.is_empty():
		fail(_msg(message, "expected non-empty"))

# --- Internals --------------------------------------------------------------
const _ARRAY_TYPES: Array[int] = [
	TYPE_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY,
	TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY,
	TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY]

## Deep-equals that normalizes Packed/typed arrays to a plain Array first, so a
## `PackedStringArray`/`Array[Vector2i]` compares equal to a matching literal.
func _eq(a, b) -> bool:
	if typeof(a) in _ARRAY_TYPES and typeof(b) in _ARRAY_TYPES:
		return _plain(a) == _plain(b)
	return a == b

func _plain(arr) -> Array:
	var out: Array = []
	for e in arr:
		out.append(e)
	return out

func _msg(custom: String, fallback: String) -> String:
	return fallback if custom.is_empty() else "%s (%s)" % [custom, fallback]

func _s(value) -> String:
	return var_to_str(value)
