class_name TraitMirror
## Pure text helpers for trait imports. Builds the read-only mirror block pasted into an
## implementing script, and recognizes the `#t` import line. No state.

const HEADER_PREFIX := "#region @trait "

# An in-progress import line: `#t`, `#t `, or `#t PartialName` (single word). g1=indent, g2=partial.
static var _re_import := RegEx.create_from_string("^(\\s*)#t(?:\\s+(\\w*))?\\s*$")

## The full mirror block for a trait: a header recording the source (so it can be re-synced
## and jumped to), the canonical body, and the closing `#endregion`.
static func block_text(trait_name: String, body: String, source_path: String) -> String:
	return "%s%s (from %s)\n%s\n#endregion" % [HEADER_PREFIX, trait_name, source_path, body]

## True when `line` is an in-progress trait import (`#t`, `#t Dam`, ...). Excludes ordinary
## comments like `#todo` (no whitespace after `#t`) and multi-word comments.
static func is_import_line(line: String) -> bool:
	return _re_import.search(line) != null

## The partial trait name typed after `#t` ("" right after `#t`/`#t `).
static func import_partial(line: String) -> String:
	var m := _re_import.search(line)
	return m.get_string(2) if m != null else ""
