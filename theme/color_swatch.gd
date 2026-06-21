class_name ColorSwatch
## A cached square ImageTexture filled with a single colour — the colour cue used by UI that can't
## tint text per-item (TabBar tabs, PopupMenu items). Cached by colour+size so the tiny image isn't
## rebuilt on every refresh.

static var _cache: Dictionary[String, ImageTexture] = {}

static func texture(color: Color, size: int = 12) -> ImageTexture:
	var key := "%d:%s" % [size, color.to_html(true)]
	if _cache.has(key):
		return _cache[key]
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	image.fill(color)
	var tex := ImageTexture.create_from_image(image)
	_cache[key] = tex
	return tex
