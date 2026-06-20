class_name TraitController
extends Node
## Coordinates the Traits feature: an in-project catalog of `#region @trait` definitions
## (the source of truth), an `#t` import menu that pastes a read-only mirror, and
## propagation that re-syncs every mirror when a definition file is saved. Decoupled:
## the view emits intents, the shell supplies file/IO callables.

signal mirrors_synced(file_count: int)

var _index := TraitIndex.new()
var _gd_files := Callable()         # () -> PackedStringArray
var _read_file := Callable()        # (path) -> String  (live buffer or disk)
var _apply_open := Callable()       # (path, text) -> bool  (true if an open tab applied it)
var _write_closed := Callable()     # (path, text) -> void
var _propagating: bool = false      # re-entrancy guard (propagation triggers more saves)

func setup(text_provider: Callable, gd_files: Callable, read_file: Callable,
		apply_open: Callable, write_closed: Callable) -> void:
	_index.set_text_provider(text_provider)
	_gd_files = gd_files
	_read_file = read_file
	_apply_open = apply_open
	_write_closed = write_closed

func build(root_dir: String) -> void:
	_index.build(root_dir)

## Known trait names — drives the view's import menu + Enter-expansion validation.
func trait_names() -> PackedStringArray:
	return _index.names()

# --- Import menu ------------------------------------------------------------

## Feeds the CodeEdit completion popup with trait names matching the partial on the
## current `#t` line (presentation via the shared mapper).
func offer_imports(view: CodeEditorView) -> void:
	var partial := TraitMirror.import_partial(view.get_line(view.get_caret_line())).to_lower()
	var items: Array[CompletionItem] = []
	for name in _index.names():
		if partial.is_empty() or name.to_lower().begins_with(partial):
			items.append(CompletionItem.new(name, CompletionItem.Kind.CLASS, CompletionItem.DETAIL_TRAIT, "", CompletionItem.LOC_USER))
	if items.is_empty():
		view.cancel_code_completion()
		return
	CompletionItemMapper.apply(view, items)
	view.update_code_completion_options(true)

## Expands a `#t Name` line into the read-only mirror block for `Name`.
func expand_import(view: CodeEditorView, trait_name: String) -> void:
	if not _index.has(trait_name):
		return
	view.insert_trait_block(TraitMirror.block_text(trait_name, _index.body_of(trait_name), _index.source_of(trait_name)))

# --- Sync on save -----------------------------------------------------------

## Called after a file is saved: refresh the index for it, and if it defines any trait,
## propagate the (possibly changed) body to every mirror across the project.
func on_file_saved(path: String, text: String) -> void:
	if _propagating:
		return
	var had_defs := not TraitBlockParser.definitions(text).is_empty()
	_index.update_file(path, text)
	if had_defs:
		_propagating = true
		_propagate()
		_propagating = false

func _propagate() -> void:
	var bodies := _index.bodies()
	var sources := _index.sources()
	var count := 0
	for file in _files():
		var current: String = _read_file.call(file)
		if current.is_empty():
			continue
		var synced := TraitSync.apply(current, bodies, sources)
		if synced == current:
			continue
		count += 1
		if not bool(_apply_open.call(file, synced)):
			_write_closed.call(file, synced)
	if count > 0:
		DebugLog.line("[trait] synced mirrors in %d file(s)" % count)
		mirrors_synced.emit(count)

func _files() -> PackedStringArray:
	var v: Variant = _gd_files.call()
	return v if v is PackedStringArray else PackedStringArray()
