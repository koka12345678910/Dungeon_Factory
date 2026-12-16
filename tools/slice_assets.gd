extends SceneTree
## Cuts the delivered art (art_source/, ignored by Godot) into the files the game loads (assets/).
## Run: godot --headless --path . --script res://tools/slice_assets.gd
## Then: godot --headless --path . --import
## Every output is optional for the game: missing files fall back to placeholders.

const SOURCE := "res://art_source/"

## Grid sheets. Keys: src, grid (columns, rows), out (paths in reading order, "" = skip),
## size (longest side), square (pad to square), main (erase everything but the main shape).
const SHEETS: Array[Dictionary] = [
	{"src": "part1/resource_icons_sheet.png", "grid": Vector2i(3, 2), "size": 160, "square": true,
		"out": ["resources/stone", "resources/iron_ore", "resources/crystal",
			"resources/iron_ingot", "resources/wood_plank", "resources/iron_sword"]},
	{"src": "part1/storage_bins_sheet.png", "grid": Vector2i(2, 2), "size": 224,
		"out": ["storage/bin_stone", "storage/bin_iron", "storage/bin_crystal", "storage/bin_generic"]},
	{"src": "part1/ui_icons_sheet.png", "grid": Vector2i(4, 2), "size": 128, "square": true,
		"out": ["ui/coin", "ui/hammer", "ui/upgrade", "ui/order", "ui/gear", "ui/bolt", "ui/gears", "ui/chest"]},
	{"src": "part1/mining_station.png", "size": 384, "out": ["machines/mine"]},
	{"src": "part1/iron_smelter.png", "size": 384, "out": ["machines/smelter"]},
	{"src": "part1/resource_sorter.png", "size": 384, "out": ["machines/sorter"]},
	{"src": "part1/selling_station.png", "size": 384, "out": ["machines/trading_station"]},
	# --- Part 2 ---
	{"src": "part2/conveyors/conveyor_tiles_sheet.png", "grid": Vector2i(2, 2), "size": 320,
		"out": ["conveyors/belt_vertical", "conveyors/belt_horizontal", "conveyors/belt_corner", "conveyors/belt_end"]},
	{"src": "part2/ui/resource_markers_sheet.png", "grid": Vector2i(3, 2), "size": 112, "square": true,
		"out": ["ui/markers/stone", "ui/markers/iron_ore", "ui/markers/crystal",
			"ui/markers/iron_ingot", "ui/markers/wood_plank", "ui/markers/iron_sword"]},
	{"src": "part2/ui/buttons/main_buttons_sheet.png", "grid": Vector2i(3, 2), "size": 160,
		"out": ["ui/buttons/tab_build", "ui/buttons/tab_upgrade", "ui/buttons/tab_orders",
			"ui/buttons/tab_build_disabled", "ui/buttons/tab_build_highlight", "ui/buttons/tab_build_pressed"]},
	{"src": "part2/ui/buttons/utility_buttons_sheet.png", "grid": Vector2i(4, 2), "size": 112,
		"out": ["ui/buttons/btn_settings", "ui/buttons/btn_close", "ui/buttons/btn_confirm", "ui/buttons/btn_back",
			"ui/buttons/btn_info", "ui/buttons/btn_sound", "ui/buttons/btn_restart", "ui/buttons/btn_play"]},
	{"src": "part2/ui/progress_bars_sheet.png", "grid": Vector2i(3, 2), "size": 120,
		"out": ["ui/progress/bar_large_empty", "", "ui/progress/bar_large_full",
			"ui/progress/bar_small_empty", "", "ui/progress/bar_small_full"]},
	{"src": "part2/ui/panels/menu_panel.png", "size": 300, "out": ["ui/panels/menu_panel"]},
	{"src": "part2/vfx/particle_effects_sheet.png", "grid": Vector2i(4, 2), "size": 64, "square": true,
		"out": ["vfx/sparks", "vfx/sparkle_gold", "vfx/embers", "vfx/sparkle_magic",
			"vfx/dust", "vfx/burst", "vfx/glow_puff", "vfx/sparkles"]},
	{"src": "part2/branding/dungeon_factory_logo.png", "size": 640, "out": ["branding/logo"]},
	# --- Part 4 (second floor) ---
	{"src": "part4/buildings/sawmill.png", "size": 384, "out": ["machines/sawmill"]},
	{"src": "part4/buildings/forge.png", "size": 384, "out": ["machines/forge"]},
	{"src": "part4/buildings/elevator.png", "size": 384, "out": ["machines/resource_lift"]},
	{"src": "part4/buildings/auto_feeder.png", "size": 384, "out": ["machines/auto_feeder"]},
	{"src": "part4/storage/bin_wood.png", "size": 224, "out": ["storage/bin_wood"]},
	{"src": "part4/storage/bin_iron_ingot.png", "size": 224, "out": ["storage/bin_ingot"]},
]

## Slat gaps measured on part2 belt_vertical.png (period 118 px): rows 257..849 = 5 slats.
const BELT_SOURCE := "part2/conveyors/belt_vertical.png"
const BELT_TILE_ROWS := Vector2i(257, 849)
const BELT_BOTTOM_CAP_START := 964
const BELT_TILE_WIDTH := 160


func _init() -> void:
	for spec in SHEETS:
		_cut_sheet(spec)
	_cut_belt()
	_stitch_bar_panel()
	_cut_pointer()
	_cut_progress_bar()
	_stitch_menu_panel()
	_save_floor()
	_save_app_icons()
	quit()


func _load(relative: String) -> Image:
	var path := SOURCE + relative
	if not FileAccess.file_exists(path):
		print("skip (missing): ", relative)
		return null
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	image.convert(Image.FORMAT_RGBA8)
	return image


func _cut_sheet(spec: Dictionary) -> void:
	var sheet := _load(spec.src)
	if sheet == null:
		return
	var grid: Vector2i = spec.get("grid", Vector2i.ONE)
	var cell := Vector2i(sheet.get_width() / grid.x, sheet.get_height() / grid.y)
	var outputs: Array = spec.out
	for index in outputs.size():
		if outputs[index] == "":
			continue
		var origin := Vector2i(index % grid.x, index / grid.x) * cell
		var image := sheet.get_region(Rect2i(origin, cell))
		if spec.get("main", true):
			image = image.get_region(_keep_main_shape(image))
		_save(_fit(image, spec.size, spec.get("square", false)), outputs[index])


func _fit(image: Image, longest_side: int, square: bool) -> Image:
	var factor := float(longest_side) / maxi(image.get_width(), image.get_height())
	image.resize(maxi(1, roundi(image.get_width() * factor)), maxi(1, roundi(image.get_height() * factor)), Image.INTERPOLATE_LANCZOS)
	if not square:
		return image
	var padded := Image.create_empty(longest_side, longest_side, false, Image.FORMAT_RGBA8)
	padded.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (Vector2i(longest_side, longest_side) - image.get_size()) / 2)
	return padded


func _save(image: Image, relative_out: String) -> void:
	var path := "res://assets/%s.png" % relative_out
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	image.save_png(path)
	print(path, " ", image.get_size())


## Seamless belt body tile + end caps for the conveyor renderer.
func _cut_belt() -> void:
	var source := _load(BELT_SOURCE)
	if source == null:
		return
	var used := _keep_main_shape(source)
	var body_x := _opaque_span(source, (BELT_TILE_ROWS.x + BELT_TILE_ROWS.y) / 2)
	var scale := float(BELT_TILE_WIDTH) / body_x.y
	var tile := source.get_region(Rect2i(body_x.x, BELT_TILE_ROWS.x, body_x.y, BELT_TILE_ROWS.y - BELT_TILE_ROWS.x))
	tile.resize(BELT_TILE_WIDTH, roundi(tile.get_height() * scale), Image.INTERPOLATE_LANCZOS)
	_save(tile, "conveyors/belt_body_tile")
	var top := source.get_region(Rect2i(used.position.x, used.position.y, used.size.x, BELT_TILE_ROWS.x - used.position.y))
	top.resize(roundi(top.get_width() * scale), roundi(top.get_height() * scale), Image.INTERPOLATE_LANCZOS)
	_save(top, "conveyors/belt_cap_top")
	var bottom := source.get_region(Rect2i(used.position.x, BELT_BOTTOM_CAP_START, used.size.x, used.end.y - BELT_BOTTOM_CAP_START))
	bottom.resize(roundi(bottom.get_width() * scale), roundi(bottom.get_height() * scale), Image.INTERPOLATE_LANCZOS)
	_save(bottom, "conveyors/belt_cap_bottom")


## Returns (first opaque x, opaque width) of a row.
func _opaque_span(image: Image, row: int) -> Vector2i:
	var first := -1
	var last := -1
	for x in image.get_width():
		if image.get_pixel(x, row).a > 0.8:
			if first < 0:
				first = x
			last = x
	return Vector2i(first, last - first + 1)


## The HUD bar art has ornaments in the middle that must not stretch. Keep the left and right
## thirds (plain frame where they meet) so the result can be used as a 9-slice.
func _stitch_bar_panel() -> void:
	var source := _load("part2/ui/panels/top_hud_panel.png")
	if source == null:
		return
	source = source.get_region(_keep_main_shape(source))
	var width := source.get_width()
	var part := int(width * 0.3)
	var stitched := Image.create_empty(part * 2, source.get_height(), false, Image.FORMAT_RGBA8)
	stitched.blit_rect(source, Rect2i(0, 0, part, source.get_height()), Vector2i.ZERO)
	stitched.blit_rect(source, Rect2i(width - part, 0, part, source.get_height()), Vector2i(part, 0))
	var factor := 96.0 / stitched.get_height()
	stitched.resize(roundi(stitched.get_width() * factor), 96, Image.INTERPOLATE_LANCZOS)
	_save(stitched, "ui/panels/bar_panel")


func _save_floor() -> void:
	var floor_image := _load("part1/stone_floor.png")
	if floor_image == null:
		return
	floor_image.resize(384, 384, Image.INTERPOLATE_LANCZOS)
	_save(floor_image, "environment/dungeon_floor")


func _save_app_icons() -> void:
	var icon := _load("part2/branding/app_icon.png")
	if icon == null:
		return
	for size: int in [192, 432, 256]:
		var copy := icon.duplicate() as Image
		copy.resize(size, size, Image.INTERPOLATE_LANCZOS)
		_save(copy, "branding/app_icon_%d" % size)
	var background := Image.create_empty(432, 432, false, Image.FORMAT_RGBA8)
	background.fill(Color("1a1216"))
	_save(background, "branding/app_icon_background_432")


## Erases everything not attached to the biggest solid shape (stray pixels, soft background glow)
## and returns the bounding box of what is left.
func _keep_main_shape(image: Image) -> Rect2i:
	var width := image.get_width()
	var height := image.get_height()
	var data := image.get_data()
	var labels := PackedInt32Array()
	labels.resize(width * height)
	var best_label := 0
	var best_count := 0
	var label := 0
	var stack := PackedInt32Array()
	for start in width * height:
		if labels[start] != 0 or data[start * 4 + 3] < 200:
			continue
		label += 1
		var count := 0
		labels[start] = label
		stack.append(start)
		while not stack.is_empty():
			var at := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			count += 1
			var x := at % width
			for next: int in [at - 1 if x > 0 else -1, at + 1 if x < width - 1 else -1, at - width, at + width]:
				if next >= 0 and next < width * height and labels[next] == 0 and data[next * 4 + 3] >= 200:
					labels[next] = label
					stack.append(next)
		if count > best_count:
			best_count = count
			best_label = label

	var keep := PackedByteArray()
	keep.resize(width * height)
	var frontier := PackedInt32Array()
	for i in width * height:
		if labels[i] == best_label:
			keep[i] = 1
			frontier.append(i)
	for step in 3:
		var next_frontier := PackedInt32Array()
		for at in frontier:
			for next: int in [at - 1, at + 1, at - width, at + width]:
				if next >= 0 and next < width * height and keep[next] == 0 and data[next * 4 + 3] >= 24:
					keep[next] = 1
					next_frontier.append(next)
		frontier = next_frontier

	var min_x := width
	var min_y := height
	var max_x := 0
	var max_y := 0
	for i in width * height:
		if keep[i] == 0:
			data[i * 4 + 3] = 0
			continue
		var x := i % width
		var y := i / width
		min_x = mini(min_x, x)
		min_y = mini(min_y, y)
		max_x = maxi(max_x, x)
		max_y = maxi(max_y, y)
	image.set_data(width, height, false, Image.FORMAT_RGBA8, data)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


# --- Part 3 -------------------------------------------------------------------------------------

## Pointing hand: cropped and padded so the fingertip sits at the bottom centre.
func _cut_pointer() -> void:
	var source := _load("part3/tutorial/tutorial_pointer.png")
	if source == null:
		return
	var image := source.get_region(_keep_main_shape(source))
	var first := image.get_width()
	var last := 0
	for y in range(image.get_height() - maxi(1, image.get_height() / 50), image.get_height()):
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.8:
				first = mini(first, x)
				last = maxi(last, x)
	var tip := (first + last + 1) / 2
	var half := maxi(tip, image.get_width() - tip)
	var padded := Image.create_empty(half * 2, image.get_height(), false, Image.FORMAT_RGBA8)
	padded.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(half - tip, 0))
	_save(_fit(padded, 256, false), "ui/tutorial_pointer")


const PROGRESS_HEIGHT := 28
## Thickness of the painted frame at PROGRESS_HEIGHT; the fill is inset by this much.
const PROGRESS_FRAME := 5


## Background: thin frame for 9-slice. Fill: the strip placed inside a transparent border of the
## same size, so a ProgressBar draws it inside the frame.
func _cut_progress_bar() -> void:
	var background := _load("part3/progress_bars/progress_bar_background.png")
	var fill := _load("part3/progress_bars/progress_bar_fill.png")
	if background == null or fill == null:
		return
	background = background.get_region(_keep_main_shape(background))
	var width := roundi(background.get_width() * float(PROGRESS_HEIGHT) / background.get_height())
	background.resize(width, PROGRESS_HEIGHT, Image.INTERPOLATE_LANCZOS)
	_save(background, "ui/progress/progress_empty")
	fill = fill.get_region(_keep_main_shape(fill))
	fill.resize(width - PROGRESS_FRAME * 2, PROGRESS_HEIGHT - PROGRESS_FRAME * 2, Image.INTERPOLATE_LANCZOS)
	var padded := Image.create_empty(width, PROGRESS_HEIGHT, false, Image.FORMAT_RGBA8)
	padded.blit_rect(fill, Rect2i(Vector2i.ZERO, fill.get_size()), Vector2i(PROGRESS_FRAME, PROGRESS_FRAME))
	_save(padded, "ui/progress/progress_fill")


## Dark sheet panel: keeps the four corner quadrants (the ornaments in the middle of each side
## would stretch), so the result can be used as a 9-slice.
func _stitch_menu_panel() -> void:
	var source := _load("part3/panels/dark_ui_panel.png")
	if source == null:
		return
	source = source.get_region(_keep_main_shape(source))
	var part := Vector2i(Vector2(source.get_size()) * 0.3)
	var stitched := Image.create_empty(part.x * 2, part.y * 2, false, Image.FORMAT_RGBA8)
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var from := corner * (source.get_size() - part)
		stitched.blit_rect(source, Rect2i(from, part), corner * part)
	_save(_fit(stitched, 200, false), "ui/panels/menu_panel_dark")
