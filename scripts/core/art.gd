class_name Art
extends RefCounted
## Safe access to optional art. A missing PNG never blocks the game: texture() returns null
## and draw_sprite() draws a coloured placeholder instead. Never preload() art.

## Forces placeholder graphics everywhere (tests use it to prove the game runs without art).
static var placeholders_only := false

static var _cache: Dictionary = {}
static var _glow: GradientTexture2D
static var _checker: ImageTexture


static func texture(path: String) -> Texture2D:
	if placeholders_only or path.is_empty():
		return null
	if _cache.has(path):
		return _cache[path]
	var result: Texture2D = null
	if ResourceLoader.exists(path):
		result = load(path) as Texture2D
	_cache[path] = result
	return result


## Draws the texture at `path` fitted into `box`, or a labelled placeholder if it is missing.
static func draw_sprite(canvas: CanvasItem, path: String, center: Vector2, box: Vector2,
		fallback_color: Color, label := "", round_shape := false, tint := Color.WHITE) -> void:
	var tex := texture(path)
	if tex == null:
		draw_placeholder(canvas, center, box, fallback_color * tint, label, round_shape)
		return
	var size := tex.get_size()
	size *= minf(box.x / size.x, box.y / size.y)
	canvas.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, tint)


static func draw_placeholder(canvas: CanvasItem, center: Vector2, box: Vector2, color: Color,
		label := "", round_shape := false) -> void:
	if round_shape:
		var radius := minf(box.x, box.y) * 0.45
		canvas.draw_circle(center, radius, color.darkened(0.4))
		canvas.draw_circle(center, radius * 0.8, color)
	else:
		var rect := Rect2(center - box * 0.5, box)
		canvas.draw_rect(rect, color.darkened(0.4))
		canvas.draw_rect(rect.grow(-6.0), color)
	if label.is_empty():
		return
	var font := ThemeDB.fallback_font
	var font_size := clampi(int(box.y * 0.22), 14, 28)
	var baseline := Vector2(center.x - box.x * 0.5, center.y + font_size * 0.35)
	canvas.draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, box.x, font_size, 6, Color.BLACK)
	canvas.draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, box.x, font_size, Color.WHITE)


## Soft white radial gradient; tint it with the draw colour for glows.
static func glow_texture() -> Texture2D:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow


## Checkerboard used when the floor texture is missing. One square = one grid cell.
static func checker_texture(cell: int) -> Texture2D:
	if _checker == null:
		var image := Image.create_empty(cell * 2, cell * 2, false, Image.FORMAT_RGBA8)
		image.fill(Color("2a2332"))
		image.fill_rect(Rect2i(0, 0, cell, cell), Color("322a3b"))
		image.fill_rect(Rect2i(cell, cell, cell, cell), Color("322a3b"))
		_checker = ImageTexture.create_from_image(image)
	return _checker


## Plain square used as a menu icon while the real art is missing.
static func color_texture(color: Color) -> Texture2D:
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)
