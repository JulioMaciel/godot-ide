class_name CompletionItem
extends RefCounted
## A single completion suggestion produced by the in-process intelligence engine.
## `type_name` is the resolved type of the member (drives chained completion).
## `location` is a CodeEdit completion location (lower = higher priority): user code
## ranks above engine/native API.

enum Kind { KEYWORD, CLASS, FUNCTION, MEMBER, VARIABLE, CONSTANT, ENUM, SIGNAL, PLAIN }

# `detail` discriminator: a CLASS-kind item that is actually a trait (so the mapper
# can colour it via the trait palette instead of the generic user-class one).
const DETAIL_TRAIT := "trait"
# `detail` discriminator: a virtual-method override stub (`insert_text` is a multi-line `func` body).
# The editor commits these specially (re-indented multi-line insert), not as a plain word replace.
const DETAIL_OVERRIDE := "override"
# `detail` discriminator: a postfix template (`<expr>.if` → `if <expr>:`). `insert_text` carries the
# `PostfixTemplate.SENTINEL`-prefixed id; the editor rewrites the line rather than inserting the text.
const DETAIL_POSTFIX := "postfix"

# Mirror CodeEdit.CodeCompletionLocation (lower sorts first).
const LOC_LOCAL := 0          # current document
const LOC_USER := 512         # other user/project code
const LOC_NATIVE := 1024      # engine / built-in API

var text: String          # display text
var kind: int
var detail: String
var type_name: String
var location: int
var insert_text: String   # what is inserted ("" -> use `text`)

func _init(p_text: String, p_kind: int, p_detail: String = "", p_type_name: String = "", p_location: int = LOC_NATIVE) -> void:
	text = p_text
	kind = p_kind
	detail = p_detail
	type_name = p_type_name
	location = p_location
	insert_text = ""

func inserted_text() -> String:
	return insert_text if not insert_text.is_empty() else text
