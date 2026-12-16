class_name BeltPainter
extends RefCounted
## Conveyor belt drawing with scrolling slats. Uses the seamless belt tile + end caps cut from the
## art pack (tools/slice_assets.gd) when present, otherwise a procedural belt in the same palette.
## The canvas that draws must have texture_repeat enabled for the scrolling tile.

const SLAT_SPACING := 24.0

const BASE := Color("3a3147")
const SLAT_DARK := Color("241e2d")
const SLAT_LIGHT := Color("50455f")
const WOOD := Color("c27434")
const WOOD_DARK := Color("6b3a17")
const METAL := Color("6f6778")
const METAL_DARK := Color("3d3644")
const BOLT := Color("a99fae")

const BODY_TEXTURE := "res://assets/conveyors/belt_body_tile.png"
const CAP_TOP_TEXTURE := "res://assets/conveyors/belt_cap_top.png"
const CAP_BOTTOM_TEXTURE := "res://assets/conveyors/belt_cap_bottom.png"
## Textured belt is wider than `width` because the tile includes the wooden rails.
const TEXTURE_WIDTH_FACTOR := 1.35
## Track (slats) columns inside the tile; everything outside them is the wooden rail.
const TRACK_X := Vector2(36.0, 124.0)
## Rails and metal end posts are drawn this much bigger; the track keeps its size.
const FRAME_SCALE := 1.5
## Width of one metal post in the cap textures.
const CAP_POST_WIDTH := 64.0


## Draws a straight belt from `from` to `to` (canvas-local). `scroll` = distance moved, in pixels.
static func draw_belt(canvas: CanvasItem, from: Vector2, to: Vector2, width: float, scroll: float) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var dir := (to - from) / length
	# Local space: x = across the belt, +y = along the movement direction.
	canvas.draw_set_transform(from, atan2(-dir.x, dir.y))
	var body := Art.texture(BODY_TEXTURE)
	if body != null:
		_draw_textured(canvas, body, length, width * TEXTURE_WIDTH_FACTOR, scroll)
		canvas.draw_set_transform(Vector2.ZERO)
		return
	scroll = fposmod(scroll, SLAT_SPACING)
	var half := width * 0.5
	var rail := maxf(width * 0.15, 8.0)
	canvas.draw_rect(Rect2(-half, 0.0, width, length), BASE)

	var y := scroll
	while y < length - 4.0:
		canvas.draw_rect(Rect2(-half + rail, y, width - rail * 2.0, 3.0), SLAT_DARK)
		canvas.draw_rect(Rect2(-half + rail, y + 3.0, width - rail * 2.0, 2.0), SLAT_LIGHT)
		y += SLAT_SPACING

	for side: float in [-half, half - rail]:
		canvas.draw_rect(Rect2(side, 0.0, rail, length), WOOD)
		canvas.draw_rect(Rect2(side, 0.0, rail, length), WOOD_DARK, false, 2.0)

	var bolt_y := 48.0
	while bolt_y < length - 24.0:
		for x: float in [-half + rail * 0.5, half - rail * 0.5]:
			canvas.draw_circle(Vector2(x, bolt_y), rail * 0.28, BOLT)
		bolt_y += 96.0

	for cap_y: float in [0.0, length]:
		var cap := Rect2(-half - 4.0, cap_y - 9.0, width + 8.0, 18.0)
		canvas.draw_rect(cap, METAL)
		canvas.draw_rect(cap, METAL_DARK, false, 2.0)
		for x: float in [-half + 6.0, half - 6.0]:
			canvas.draw_circle(Vector2(x, cap_y), 4.0, BOLT)
	canvas.draw_set_transform(Vector2.ZERO)


## Only the track scrolls; rails and end posts stand still.
static func _draw_textured(canvas: CanvasItem, body: Texture2D, length: float, width: float, scroll: float) -> void:
	var k := width / body.get_width()
	var track_half := (TRACK_X.y - TRACK_X.x) * k * 0.5
	var frame_k := k * FRAME_SCALE
	var rail := TRACK_X.x * frame_k
	# Slats move towards +y: shift the texture window backwards by the scrolled distance.
	var offset := fposmod(scroll, body.get_height() * k) / k
	canvas.draw_texture_rect_region(body, Rect2(-track_half, 0.0, track_half * 2.0, length),
			Rect2(TRACK_X.x, -offset, TRACK_X.y - TRACK_X.x, length / k))
	canvas.draw_texture_rect_region(body, Rect2(-track_half - rail, 0.0, rail, length),
			Rect2(0.0, 0.0, TRACK_X.x, length / frame_k))
	canvas.draw_texture_rect_region(body, Rect2(track_half, 0.0, rail, length),
			Rect2(TRACK_X.y, 0.0, body.get_width() - TRACK_X.y, length / frame_k))
	_draw_cap(canvas, Art.texture(CAP_TOP_TEXTURE), track_half + rail * 0.5, frame_k, 0.0, 0.75)
	_draw_cap(canvas, Art.texture(CAP_BOTTOM_TEXTURE), track_half + rail * 0.5, frame_k, length, 0.3)


## End cap: two metal posts centred on the rails and the crossbar between them.
## `anchor` = part of the cap height that lies before `y`.
static func _draw_cap(canvas: CanvasItem, cap: Texture2D, rail_center: float, k: float, y: float, anchor: float) -> void:
	if cap == null:
		return
	var size := cap.get_size()
	var post := Vector2(CAP_POST_WIDTH, size.y) * k
	var top := y - post.y * anchor
	var inner := rail_center - post.x * 0.5
	canvas.draw_texture_rect_region(cap, Rect2(-inner, top, inner * 2.0, post.y),
			Rect2(CAP_POST_WIDTH, 0.0, size.x - CAP_POST_WIDTH * 2.0, size.y))
	canvas.draw_texture_rect_region(cap, Rect2(-inner - post.x, top, post.x, post.y), Rect2(0.0, 0.0, CAP_POST_WIDTH, size.y))
	canvas.draw_texture_rect_region(cap, Rect2(inner, top, post.x, post.y),
			Rect2(size.x - CAP_POST_WIDTH, 0.0, CAP_POST_WIDTH, size.y))
