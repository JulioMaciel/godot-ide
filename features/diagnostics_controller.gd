class_name DiagnosticsController
extends Node
## Owns the diagnostics state from three sources, **merged** per file: the GDScript compiler
## (`--check-only`, red errors), the in-process style linter (`GdLinter`, yellow warnings), and
## trait-mirror collision warnings (`TraitCollision`). The shell runs a validation pass only when
## the user *settles* — leaving the edited line, blurring the view, explicit save, or tab
## activation — never mid-typing (so the Problems panel doesn't churn over half-typed code). Gated
## independently by `editor/diagnostics`, `editor/lint_warnings` and `editor/traits_enabled`. Thin
## policy layer; the shell renders.

signal file_diagnostics_changed(file_path: String, diagnostics: Array[Diagnostic])
signal totals_changed(errors: int, warnings: int)

const _LINT_DEBOUNCE := 0.4

var _checker: GdScriptChecker
var _engine: CompletionEngine                    # supplies strenum binding for the arg validator
var _compiler: Dictionary[String, Array] = {}   # file -> Array[Diagnostic] (errors)
var _lint: Dictionary[String, Array] = {}        # file -> Array[Diagnostic] (warnings)
var _trait: Dictionary[String, Array] = {}       # file -> Array[Diagnostic] (trait collisions)
var _shadow: Dictionary[String, Array] = {}      # file -> Array[Diagnostic] (shadowed-name errors)
var _duplicate: Dictionary[String, Array] = {}   # file -> Array[Diagnostic] (duplicate-member errors)
var _strenum: Dictionary[String, Array] = {}     # file -> Array[Diagnostic] (strenum-arg warnings)

var _lint_timer: Timer
var _pending_lint_path: String = ""
var _pending_lint_text: String = ""

func setup(checker: GdScriptChecker) -> void:
	_checker = checker
	_checker.checked.connect(_on_checked)
	_lint_timer = Timer.new()
	_lint_timer.one_shot = true
	_lint_timer.wait_time = _LINT_DEBOUNCE
	_lint_timer.timeout.connect(_run_pending_lint)
	add_child(_lint_timer)

## Supplies the completion engine the strenum-argument validator needs (binding + member resolution).
## Optional: without it the strenum source stays empty.
func set_strenum_engine(engine: CompletionEngine) -> void:
	_engine = engine

# --- Compiler (subprocess) --------------------------------------------------

func check(abs_path: String) -> void:
	if Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DIAGNOSTICS_ENABLED, true):
		_checker.check(abs_path)

func _on_checked(file_path: String, diagnostics: Array[Diagnostic]) -> void:
	_store(_compiler, file_path, diagnostics)

# --- Linter (in-process, debounced) -----------------------------------------

## Schedules the as-you-type analysis (style lint + trait collisions) of `text` for `abs_path`,
## coalesced on a short debounce. Each sub-pass is gated independently in `_run_pending_lint`.
func request_lint(abs_path: String, text: String) -> void:
	if not (_lint_enabled() or _traits_enabled() or _shadow_enabled() or _duplicate_enabled()):
		return
	_pending_lint_path = abs_path
	_pending_lint_text = text
	_lint_timer.start()

func _run_pending_lint() -> void:
	if _pending_lint_path.is_empty():
		return
	if _lint_enabled():
		_store(_lint, _pending_lint_path, GdLinter.lint(_pending_lint_text))
		_store(_strenum, _pending_lint_path, StrenumArgLint.check(_pending_lint_text, _engine))
	if _traits_enabled():
		_store(_trait, _pending_lint_path, TraitCollision.check(_pending_lint_text))
	if _shadow_enabled():
		_store(_shadow, _pending_lint_path, ShadowLint.check(_pending_lint_text))
	if _duplicate_enabled():
		_store(_duplicate, _pending_lint_path, MemberCollision.check(_pending_lint_text))
	_pending_lint_path = ""
	_pending_lint_text = ""

## Synchronous lint store (no debounce) — used by the project-wide scan, which lints many files
## back-to-back and can't share the single-pending debounce slot.
func lint_now(abs_path: String, text: String) -> void:
	if _lint_enabled():
		_store(_lint, abs_path, GdLinter.lint(text))
		_store(_strenum, abs_path, StrenumArgLint.check(text, _engine))
	if _shadow_enabled():
		_store(_shadow, abs_path, ShadowLint.check(text))
	if _duplicate_enabled():
		_store(_duplicate, abs_path, MemberCollision.check(text))

func _lint_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.LINT_WARNINGS, true)

func _traits_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.TRAITS_ENABLED, true)

func _shadow_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.SHADOW_ERRORS, true)

func _duplicate_enabled() -> bool:
	return Settings.get_bool(SettingsKeys.SECTION_EDITOR, SettingsKeys.DUPLICATE_MEMBERS, true)

# --- Queries ----------------------------------------------------------------

func diagnostics_for(file_path: String) -> Array[Diagnostic]:
	return _merged(file_path)

func all_diagnostics() -> Array[Diagnostic]:
	var paths: Dictionary[String, bool] = {}
	for path in _compiler:
		paths[path] = true
	for path in _lint:
		paths[path] = true
	for path in _trait:
		paths[path] = true
	for path in _shadow:
		paths[path] = true
	for path in _duplicate:
		paths[path] = true
	for path in _strenum:
		paths[path] = true
	var out: Array[Diagnostic] = []
	for path in paths:
		out.append_array(_merged(path))
	return out

# --- Clearing (live setting toggles) ----------------------------------------

func clear_file(file_path: String) -> void:
	var had := _compiler.erase(file_path)
	had = _lint.erase(file_path) or had
	had = _trait.erase(file_path) or had
	had = _shadow.erase(file_path) or had
	had = _duplicate.erase(file_path) or had
	had = _strenum.erase(file_path) or had
	if had:
		file_diagnostics_changed.emit(file_path, [] as Array[Diagnostic])
		_emit_totals()

func clear_compiler() -> void:
	_clear_source(_compiler)

func clear_lints() -> void:
	_clear_source(_lint)

func clear_traits() -> void:
	_clear_source(_trait)

func clear_shadow() -> void:
	_clear_source(_shadow)

func clear_duplicate() -> void:
	_clear_source(_duplicate)

func clear_strenum() -> void:
	_clear_source(_strenum)

# --- Internals --------------------------------------------------------------

func _store(source: Dictionary[String, Array], file_path: String, diagnostics: Array[Diagnostic]) -> void:
	if diagnostics.is_empty():
		source.erase(file_path)
	else:
		source[file_path] = diagnostics
	file_diagnostics_changed.emit(file_path, _merged(file_path))
	_emit_totals()

func _clear_source(source: Dictionary[String, Array]) -> void:
	var paths := source.keys()
	source.clear()
	for path: String in paths:
		file_diagnostics_changed.emit(path, _merged(path))
	_emit_totals()

func _merged(file_path: String) -> Array[Diagnostic]:
	var out: Array[Diagnostic] = []
	for diag in _compiler.get(file_path, []):
		out.append(diag)
	for diag in _lint.get(file_path, []):
		out.append(diag)
	for diag in _trait.get(file_path, []):
		out.append(diag)
	for diag in _shadow.get(file_path, []):
		out.append(diag)
	for diag in _duplicate.get(file_path, []):
		out.append(diag)
	for diag in _strenum.get(file_path, []):
		out.append(diag)
	return out

func _emit_totals() -> void:
	var errors := 0
	var warnings := 0
	for diag in all_diagnostics():
		if diag.is_error():
			errors += 1
		else:
			warnings += 1
	totals_changed.emit(errors, warnings)
