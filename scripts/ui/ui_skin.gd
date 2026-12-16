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
