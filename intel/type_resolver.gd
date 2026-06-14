class_name TypeResolver
## Resolves the type name of a receiver expression (the token before a `.`).
## Heuristic, not a full type system: handles `self`, known class names, and
## locally-declared typed variables — the common cases.

## Returns a type name (engine class or project class_name), or "" if unknown.
static func resolve(text: String, receiver: String, project_index: ProjectClassIndex) -> String:
	if receiver == "self":
		var base := DocumentScanner.extends_base(text)
		return base if not base.is_empty() else "RefCounted"
	if ClassDB.class_exists(receiver):
		return receiver
	if not project_index.path_of(receiver).is_empty():
		return receiver
	return DocumentScanner.var_type(text, receiver)
