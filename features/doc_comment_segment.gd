class_name DocCommentSegment
extends RefCounted
## One styled run of a rendered `##` documentation line: the visible text plus the inline styles
## that were active over it. Pure data (the project's "struct = plain class" convention); produced
## by DocCommentMarkup and consumed by DocCommentRenderer's draw. The BBCode tags themselves are
## never part of a segment's text — they are concealed during parsing.

var text: String = ""
var code: bool = false
var bold: bool = false
var italic: bool = false
var underline: bool = false
var has_color: bool = false
var color: Color = Color.WHITE
