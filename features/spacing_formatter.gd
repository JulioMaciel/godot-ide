class_name SpacingFormatter
## Pure, stateless line-level spacing normalizer. Adds canonical spacing around an
## assignment `=` and after a `var`/`const` type-hint `:`. Applied on a settle-timer
## (after typing pauses) so it sees complete operators — distinguishing `=` from
## `==`/`:=`/`+=`/`=>` is reliable only once the whole operator is typed.
##
## Conservative by design: a line containing a string or comment is left untouched (so
## literal text like "a=b" is never reformatted). Only assignment `=` and var/const
## declaration colons are normalized; comparison/compound operators and param/dict/slice
## colons are intentionally left alone.

# Assignment `=`: an operand char, optional spaces, a lone `=` (not part of `==`/`=>`/
# `+=`/`:=`…), optional spaces, a following value char. The operand/value are anchors
# (lookahead doesn't consume the value).
static var _re_assign := RegEx.create_from_string("([\\w\\)\\]])\\s*=(?![=>])\\s*(?=[^=\\s])")
# A `var`/`const NAME : type` colon (not `:=`), with a type following.
static var _re_decl_colon := RegEx.create_from_string("((?:var|const)\\s+\\w+)\\s*:(?!=)\\s*(?=\\S)")

## Returns the normalized line (may equal the input).
static func format(line: String) -> String:
	if line.contains("\"") or line.contains("'") or line.contains("#"):
		return line
	var out := _re_decl_colon.sub(line, "$1: ", true)
	out = _re_assign.sub(out, "$1 = ", true)
	return out
