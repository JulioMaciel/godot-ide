class_name TraitBlock
extends RefCounted
## One parsed `#region @trait Name ... #endregion` block in a document. A *definition*
## lives in its own trait file (no source); a *mirror* is an imported copy that records
## the source trait file it was generated from (so it can be re-synced and jumped to).
## Pure data — the parser fills it.

var trait_name: String
var body: String              # lines between the markers (exclusive), joined by "\n"
var source_path: String       # mirror: the def file it came from; "" for a definition
var start_line: int           # index of the `#region` line
var end_line: int             # index of the `#endregion` line

func _init(p_name: String, p_body: String, p_source: String, p_start: int, p_end: int) -> void:
	trait_name = p_name
	body = p_body
	source_path = p_source
	start_line = p_start
	end_line = p_end

func is_mirror() -> bool:
	return not source_path.is_empty()
