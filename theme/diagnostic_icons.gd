class_name DiagnosticIcons
## Cached gutter dot textures for diagnostics (drawn once, reused). Error = red dot,
## warning = yellow dot. Colors come from the central palette.

static var _error: ImageTexture
static var _warning: ImageTexture

static func error_icon() -> ImageTexture:
	if _error == null:
		_error = _dot(ThemeProvider.ERROR)
	return _error

static func warning_icon() -> ImageTexture:
	if _warning == null:
		_warning = _dot(ThemeProvider.WARNING)
	return _warning

static func _dot(color: Color) -> ImageTexture:
	var size := 16
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var center := Vector2(size / 2.0, size / 2.0)
	var radius := size * 0.30
	for y in size:
		for x in size:
			if Vector2(x + 0.5, y + 0.5).distance_to(center) <= radius:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)
