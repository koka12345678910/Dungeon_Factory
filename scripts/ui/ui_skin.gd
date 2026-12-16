class_name UiSkin
extends RefCounted
## Optional textured skin for the HUD from the UI art pack (assets/ui/panels, buttons).
## Every piece is applied only if its file exists; otherwise the flat theme in main_theme.tres stays.

const BAR_PANEL := "res://assets/ui/panels/bar_panel.png"
## Content padding that clears the painted frame of BAR_PANEL (left, top, right, bottom).
const BAR_PADDING := Vector4(40, 32, 40, 28)
const TAB_ART := {
	&"build": "res://assets/ui/buttons/tab_build.png",
	&"build_alert": "res://assets/ui/buttons/tab_build_highlight.png",
	&"upgrade": "res://assets/ui/buttons/tab_upgrade.png",
	&"orders": "res://assets/ui/buttons/tab_orders.png",
}
const BUTTON_CLOSE := "res://assets/ui/buttons/btn_close.png"
const BUTTON_SETTINGS := "res://assets/ui/buttons/btn_settings.png"
## Dark sheet panel with corner ornaments; texture border and content padding.
const MENU_PANEL := "res://assets/ui/panels/menu_panel_dark.png"
const MENU_MARGIN := 46.0
const MENU_PADDING := Vector4(30, 30, 30, 30)
const PROGRESS_EMPTY := "res://assets/ui/progress/progress_empty.png"
const PROGRESS_FILL := "res://assets/ui/progress/progress_fill.png"
## Frame thickness inside the progress art (see tools/slice_assets.gd).
const PROGRESS_FRAME := 5.0


## 9-slice panel. `margin` = texture border kept unscaled, `padding` = space for the content.
static func panel(path: String, margin: float, padding: Vector4, margin_vertical := -1.0) -> StyleBoxTexture:
	var texture := Art.texture(path)
	if texture == null:
		return null
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.texture_margin_left = margin
	box.texture_margin_right = margin
	box.texture_margin_top = margin if margin_vertical < 0.0 else margin_vertical
	box.texture_margin_bottom = box.texture_margin_top
	box.content_margin_left = padding.x
	box.content_margin_top = padding.y
	box.content_margin_right = padding.z
	box.content_margin_bottom = padding.w
	return box


static func apply_panel(control: Control, path: String, margin: float, padding: Vector4, margin_vertical := -1.0) -> void:
	var box := panel(path, margin, padding, margin_vertical)
	if box != null:
		control.add_theme_stylebox_override(&"panel", box)


## Textured progress bar: framed background, fill drawn inside the frame. Needs both files.
static func apply_progress(bar: ProgressBar) -> bool:
	var background := panel(PROGRESS_EMPTY, 12.0, Vector4.ZERO, 7.0)
	var fill := panel(PROGRESS_FILL, PROGRESS_FRAME + 1.0, Vector4(PROGRESS_FRAME, 0, PROGRESS_FRAME, 0), 0.0)
	if background == null or fill == null:
		return false
	bar.add_theme_stylebox_override(&"background", background)
	bar.add_theme_stylebox_override(&"fill", fill)
	bar.custom_minimum_size.y = background.texture.get_height()
	return true


## Framed icon art on a flat button: the art already is the button.
static func apply_art_button(button: Button, path: String) -> bool:
	var texture := Art.texture(path)
	if texture == null:
		return false
	var empty := StyleBoxEmpty.new()
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.icon = texture
	button.expand_icon = true
	button.text = ""
	return true


static func tab_texture(key: StringName) -> Texture2D:
	return Art.texture(TAB_ART.get(key, ""))
