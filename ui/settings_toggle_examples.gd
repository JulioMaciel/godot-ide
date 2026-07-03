class_name SettingsToggleExamples
## Pure content: a short before/after GDScript sample for each toggle-able `SettingsKeys` entry
## in the Settings panel, shown when its row is expanded. A key with no entry here gets no
## disclosure control on its row (not every toggle has a meaningful code sample).

static func example_for(key: StringName) -> String:
	return _examples().get(key, "")

static func _examples() -> Dictionary[StringName, String]:
	var e: Dictionary[StringName, String] = {}

	e[SettingsKeys.AUTOCOMPLETE_ENABLED] = "var s: Sprite2D\ns.   # texture, position, rotation, …"
	e[SettingsKeys.AUTO_SAVE] = "# edit a file, stop typing ~1.5s\n# → written to disk automatically"
	e[SettingsKeys.AUTO_TYPE_BY_VALUE] = "var v := Vector2(1, 2)   →   var v: Vector2 = Vector2(1, 2)"
	e[SettingsKeys.INLAY_TYPE_HINTS] = "var hp := 100        100  : int"
	e[SettingsKeys.SIGNATURE_HELP] = "move(  →  move(target: Vector2, speed: float)"
	e[SettingsKeys.HIDE_PRIVATE_MEMBERS] = "self.   # _internal_state hidden, health/position shown"
	e[SettingsKeys.OVERRIDE_COMPLETION] = "_pro   →   func _process(delta: float) -> void:\n           pass"
	e[SettingsKeys.POSTFIX_COMPLETION] = "velocity.length().if   →   if velocity.length():"
	e[SettingsKeys.AUTO_SPACE] = "var x=5   →   var x = 5"
	e[SettingsKeys.QUICK_SYMBOLS] = "@   at line start   →   @onready / @export list"
	e[SettingsKeys.INPUT_SHIFTING] = "7   →   &&\n\\   →   ||"
	e[SettingsKeys.NEWLINE_SUGAR] = "v    →   var \nf    →   func () -> void:"
	e[SettingsKeys.VAR_VALUE_SUGAR] = "var x 9   →   var x: int = 9"
	e[SettingsKeys.FORCE_RETURN_TYPE] = "func f():   →   func f() -> void:"
	e[SettingsKeys.HIGHLIGHT_CURRENT_LINE] = "# the line the caret sits on\n# gets a faint background tint"
	e[SettingsKeys.LINE_COMMENT_BUTTON] = "# a floating toggle appears\n# on the focused line's gutter"
	e[SettingsKeys.DOC_COMMENT_PREVIEW] = "## Returns the [b]clamped[/b] value.   →   styled inline"
	e[SettingsKeys.DOUBLE_CTRL_COMMENT] = "Ctrl Ctrl (double-tap)   →   toggle line/block comment"
	e[SettingsKeys.TRAITS_ENABLED] = "#t Damageable   →   #region @trait Damageable (from res://…)\n    …mirrored code…\n#endregion"
	e[SettingsKeys.DIAGNOSTICS_ENABLED] = "var x: int =   # error: expected expression"
	e[SettingsKeys.LINT_WARNINGS] = "var data := cfg.get(\"k\")   # ':=' on .get() infers Variant"
	e[SettingsKeys.SHADOW_ERRORS] = "var scale := 2   # 'scale' shadows Node2D.scale → error"
	e[SettingsKeys.DUPLICATE_MEMBERS] = "var foo: int\nfunc foo():   # duplicate member 'foo' → error\n    pass"

	return e
