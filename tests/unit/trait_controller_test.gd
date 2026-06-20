extends "res://tests/framework/node_test_case.gd"
## e2e for TraitController — the trait catalog, `#t` expansion, and (the headline) re-sync of every
## mirror when a definition file is saved. Driven through its injected IO callables with an in-memory
## file map (no disk).

const DEF := "res://traits/dmg.gd"
const HOST := "res://player.gd"
const DEF_TEXT := "#region @trait Damageable\nfunc hurt():\n\tpass\n#endregion"

var _files: Dictionary[String, String] = {}
var _written: Dictionary[String, String] = {}
var _synced_count := -1


func before_test() -> void:
	super.before_test()
	_files = {}
	_written = {}
	_synced_count = -1
	var ctrl: TraitController = _mount(TraitController.new())
	ctrl.setup(
		func(p: String) -> String: return _files.get(p, ""),                 # text_provider
		func() -> PackedStringArray: return PackedStringArray(_files.keys()), # gd_files
		func(p: String) -> String: return _files.get(p, ""),                 # read_file
		func(_p: String, _t: String) -> bool: return false,                  # apply_open: treat as closed
		func(p: String, t: String) -> void: _written[p] = t)                 # write_closed: capture
	ctrl.mirrors_synced.connect(func(c: int) -> void: _synced_count = c)
	_ctrl = ctrl

var _ctrl: TraitController


func _make_view(content: String) -> CodeEditorView:
	var view: CodeEditorView = _mount(CodeEditorView.new())
	view.bind_document(EditorDocument.new("res://h.gd", content), GdScriptHighlighterFactory.create(content), 4)
	return view


func test_trait_names_after_save() -> void:
	_files[DEF] = DEF_TEXT
	_ctrl.on_file_saved(DEF, DEF_TEXT)
	assert_has(_ctrl.trait_names(), "Damageable")


func test_expand_import_inserts_mirror_block() -> void:
	_files[DEF] = DEF_TEXT
	_ctrl.on_file_saved(DEF, DEF_TEXT)
	var view := _make_view("#t Damageable")
	view.set_caret_line(0)
	view.set_caret_column(13)
	_ctrl.expand_import(view, "Damageable")
	assert_contains(view.text, "#region @trait Damageable (from res://traits/dmg.gd)")
	assert_contains(view.text, "func hurt():")


func test_saving_definition_resyncs_stale_mirror() -> void:
	_files[DEF] = DEF_TEXT
	_files[HOST] = "#region @trait Damageable (from res://traits/dmg.gd)\nold body\n#endregion"
	_ctrl.on_file_saved(DEF, DEF_TEXT)
	assert_eq(_synced_count, 1)
	assert_contains(_written[HOST], "func hurt():")  # mirror body updated to the canonical one
	assert_false(_written[HOST].contains("old body"))


func test_unknown_trait_expand_is_noop() -> void:
	var view := _make_view("#t Ghost")
	view.set_caret_line(0)
	_ctrl.expand_import(view, "Ghost")  # not in the index
	assert_eq(view.text, "#t Ghost")
