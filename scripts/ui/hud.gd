class_name HUD
extends CanvasLayer
## Permanent screen furniture: top bar (gold, income, order), floor buttons, hint, combo counter,
## toasts and the bottom tabs. The pop-up pages are in MenuSheet. Reads game state through
## GameController and updates only from signals. Texts are keys from data/i18n/strings.csv; composed
## ones use tr() and are rebuilt on NOTIFICATION_TRANSLATION_CHANGED.

signal play_area_changed(area: Rect2)
signal sfx(event: StringName)
## The player opened the Build sheet; `source` = "tab" or "slot".
signal build_menu_opened(source: String)

enum Sheet { NONE, BUILD, UPGRADE, ORDERS, SETTINGS }

const ICON_COIN := "res://assets/ui/coin.png"
const ICON_BUILD := "res://assets/ui/hammer.png"
const ICON_UPGRADE := "res://assets/ui/upgrade.png"
const ICON_ORDER := "res://assets/ui/order.png"
const ICON_SETTINGS := "res://assets/ui/gear.png"
## Layout in viewport units. The bars have fixed heights, so the factory area depends only on the
## screen and its safe margins, never on what the menus or buttons currently show.
const EDGE := 12.0
const TOP_BAR_HEIGHT := 124.0
const BOTTOM_BAR_HEIGHT := 204.0
## Vertical room kept free under the top bar for floor buttons, hint and combo.
const HINT_SPACE := 70.0
## Gap between the bottom bar and the factory area / the sheet.
const PLAY_GAP := 8.0
const SHEET_GAP := 10.0
## Gap between the top bar and the tallest sheet.
const SHEET_TOP_GAP := 4.0
## Width left to the floor buttons and the combo counter at both ends of the hint row.
const HINT_SIDE := 156.0
const HINT_FONT_SIZE := 26
const ORDER_FILL_TIME := 0.35
## The combo counter appears from this many sorts in a row.
const COMBO_VISIBLE_FROM := 2
const TOAST_TIME := 1.8
## The floor tip stays longer; a tap on the field, a menu or a floor switch closes it.
const TIP_TIME := 8.0

## Simulated notch and gesture bar (left, top, right, bottom in window pixels) for desktop testing.
var fake_safe_insets := Vector4.ZERO

var _game: GameController
var _margins := Vector4.ZERO
var _income_timer := 0.0
var _coin_tween: Tween
var _toast_tween: Tween
## Waiting messages: [text, is_tip].
var _toast_queue: Array[Array] = []
var _tip_visible := false
var _toast_burst: CPUParticles2D
var _bar_tween: Tween
var _combo_tween: Tween
var _floor_buttons: Dictionary[StringName, Button] = {}

@onready var _safe_area: Control = $SafeArea
@onready var _top_bar: Control = %TopBar
@onready var _coin_icon: TextureRect = %CoinIcon
@onready var _gold_label: Label = %GoldLabel
@onready var _income_label: Label = %IncomeLabel
@onready var _order_label: Label = %OrderLabel
@onready var _order_bar: ProgressBar = %OrderBar
@onready var _menu_button: Button = %MenuButton
@onready var _floor_nav: HBoxContainer = %FloorNav
@onready var _hint_label: Label = %HintLabel
@onready var _combo_label: Label = %ComboLabel
@onready var _toast: Control = %Toast
@onready var _toast_label: Label = %ToastLabel
@onready var _sheet: MenuSheet = %Sheet
@onready var _close_button: Button = %CloseButton
@onready var _bottom_bar: Control = %BottomBar
@onready var _build_tab: Button = %BuildTab
@onready var _upgrade_tab: Button = %UpgradeTab
@onready var _orders_tab: Button = %OrdersTab


func setup(game: GameController) -> void:
	_game = game
	game.economy.gold_changed.connect(_on_gold_changed)
	game.orders.progress_changed.connect(func(_progress: int, _target: int) -> void: _refresh_order())
	game.orders.completed.connect(_on_order_completed)
	game.progress_changed.connect(_refresh)
	game.routing_changed.connect(func() -> void:
		_update_sheet()
		_update_hint())
	game.floor_opened.connect(_on_floor_opened)
	game.combo.changed.connect(_on_combo_changed)
	game.combo.milestone.connect(_on_combo_milestone)
	game.combo.ended.connect(_on_combo_ended)
	game.floors.transfer.changed.connect(_update_sheet)
	game.floors.floor_added.connect(_connect_floor)
	game.floors.shown_changed.connect(func(_id: StringName) -> void:
		_close_tip()
		_refresh())
	for floor in game.floors.all():
		_connect_floor(floor)

	_build_tab.pressed.connect(_on_tab_pressed.bind(Sheet.BUILD))
	_upgrade_tab.pressed.connect(_on_tab_pressed.bind(Sheet.UPGRADE))
	_orders_tab.pressed.connect(_on_tab_pressed.bind(Sheet.ORDERS))
	_menu_button.pressed.connect(_on_tab_pressed.bind(Sheet.SETTINGS))
	_close_button.pressed.connect(close_sheet)
	get_viewport().size_changed.connect(_on_viewport_resized)

	_toast_burst = FxLayer.make_coin_emitter(16)
	add_child(_toast_burst)
	move_child(_toast_burst, 0)  # behind the toast, so coins never cover its text
	_apply_icons()
	_sheet.setup(game, _order_bar)
	_sheet.sfx.connect(sfx.emit)
	_sheet.toast_requested.connect(_show_toast)
	_sheet.close_requested.connect(close_sheet)
	_layout_panels()
	if fake_safe_insets == Vector4.ZERO:
		fake_safe_insets = _fake_safe_insets()
	_order_bar.step = 0.001
	if game.orders.definition != null:
		_order_bar.max_value = game.orders.get_target()
		_order_bar.value = game.orders.progress
	_gold_label.text = str(game.economy.gold)
	_combo_label.visible = false
	_toast.visible = false
	_on_viewport_resized()
	_refresh()


func _connect_floor(floor: FactoryController) -> void:
	floor.build_slot_tapped.connect(func(_slot_id: StringName) -> void:
		open_sheet(Sheet.BUILD)
		build_menu_opened.emit("slot"))
	floor.field_tapped.connect(_on_field_tapped)
	floor.item_sorted.connect(func(_id: StringName, _manual: bool) -> void: _update_hint())
	floor.tutorial_finished.connect(func(_by_player: bool) -> void: _update_hint())


func _notification(what: int) -> void:
	if _game == null:
		return
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_on_viewport_resized()
	elif what == NOTIFICATION_TRANSLATION_CHANGED:
		_income_timer = 0.0
		_refresh()


func open_sheet(sheet: Sheet) -> void:
	_sheet.open(sheet)
	_close_tip()
	_sync_tabs()


func is_sheet_open() -> bool:
	return _sheet.page != Sheet.NONE


func close_sheet() -> void:
	_sheet.close()
	_sync_tabs()
	_show_next_toast()


func _process(delta: float) -> void:
	if _game == null:
		return
	_income_timer -= delta
	if _income_timer <= 0.0:
		_income_timer = 0.5
		_income_label.text = tr("INCOME") % _game.economy.get_income_per_second()


# --- Layout -------------------------------------------------------------------------------

## The permanent bars and the sheet are placed independently: opening or filling the sheet can
## never move the bottom bar or change the factory area.
func _layout_panels() -> void:
	_top_bar.custom_minimum_size.y = TOP_BAR_HEIGHT
	_top_bar.offset_top = EDGE
	_top_bar.offset_bottom = EDGE + TOP_BAR_HEIGHT
	_bottom_bar.custom_minimum_size.y = BOTTOM_BAR_HEIGHT
	_bottom_bar.offset_top = -EDGE - BOTTOM_BAR_HEIGHT
	_bottom_bar.offset_bottom = -EDGE
	_sheet.offset_bottom = -EDGE - BOTTOM_BAR_HEIGHT - SHEET_GAP
	_sheet.offset_top = _sheet.offset_bottom
	for control: Control in [_hint_label, _floor_nav, _combo_label]:
		control.offset_top = EDGE + TOP_BAR_HEIGHT + 6.0
		control.offset_bottom = control.offset_top + HINT_SPACE - 8.0


## Only a new screen size or safe area moves the factory area.
func _on_viewport_resized() -> void:
	_apply_safe_area()
	_emit_play_area()
	var free := get_viewport().get_visible_rect().size.y - _margins.y - _margins.w \
			- EDGE * 2.0 - TOP_BAR_HEIGHT - BOTTOM_BAR_HEIGHT - SHEET_GAP - SHEET_TOP_GAP
	var frame := _sheet.get_theme_stylebox(&"panel").get_minimum_size().y
	var header := (%SheetHeader as Control).get_combined_minimum_size().y
	_sheet.max_list_height = free - frame - header - (%SheetBox as Control).get_theme_constant(&"separation")


## Keeps the HUD away from notches and gesture bars on phones. On desktop it does nothing unless
## the game runs with `-- --fake-safe-area=left,top,right,bottom` (window pixels) for testing.
func _apply_safe_area() -> void:
	var window := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
	var safe := Rect2()
	var fake := fake_safe_insets
	if fake != Vector4.ZERO:
		safe = Rect2(window.position + Vector2(fake.x, fake.y), window.size - Vector2(fake.x + fake.z, fake.y + fake.w))
	elif OS.has_feature("mobile"):
		safe = Rect2(DisplayServer.get_display_safe_area())
	_margins = safe_margins(safe, window, get_viewport().get_visible_rect().size)
	_safe_area.offset_left = _margins.x
	_safe_area.offset_top = _margins.y
	_safe_area.offset_right = -_margins.z
	_safe_area.offset_bottom = -_margins.w


## Insets (left, top, right, bottom) in viewport units that keep the UI inside `safe_rect`.
## Both rects are in screen pixels; the viewport is the stretched canvas (720 wide here).
## Pure function so it can be unit-tested with any notch layout.
static func safe_margins(safe_rect: Rect2, window_rect: Rect2, viewport_size: Vector2) -> Vector4:
	if window_rect.size.x <= 0.0 or window_rect.size.y <= 0.0 or safe_rect.size.x <= 0.0 or safe_rect.size.y <= 0.0:
		return Vector4.ZERO
	var safe := safe_rect.intersection(window_rect)
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return Vector4.ZERO
	var k := viewport_size / window_rect.size
	return Vector4((safe.position.x - window_rect.position.x) * k.x, (safe.position.y - window_rect.position.y) * k.y,
			(window_rect.end.x - safe.end.x) * k.x, (window_rect.end.y - safe.end.y) * k.y)


static func _fake_safe_insets() -> Vector4:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fake-safe-area="):
			var parts := arg.get_slice("=", 1).split(",")
			if parts.size() == 4:
				return Vector4(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
	return Vector4.ZERO


## The free space between the top bar (+ hint) and the bottom bar, for the factory field.
## Computed from constants, not from current control rects, which are wrong while containers
## are still sorting.
static func play_area(viewport_size: Vector2, margins: Vector4) -> Rect2:
	var top := margins.y + EDGE + TOP_BAR_HEIGHT + HINT_SPACE
	var bottom := viewport_size.y - margins.w - EDGE - BOTTOM_BAR_HEIGHT - PLAY_GAP
	return Rect2(margins.x, top, viewport_size.x - margins.x - margins.z, maxf(bottom - top, 100.0))


func _emit_play_area() -> void:
	play_area_changed.emit(play_area(get_viewport().get_visible_rect().size, _margins))


func _apply_icons() -> void:
	_coin_icon.texture = Art.texture(ICON_COIN)
	_coin_icon.pivot_offset = _coin_icon.custom_minimum_size * 0.5
	_build_tab.icon = Art.texture(ICON_BUILD)
	_upgrade_tab.icon = Art.texture(ICON_UPGRADE)
	_orders_tab.icon = Art.texture(ICON_ORDER)
	_menu_button.icon = Art.texture(ICON_SETTINGS)
	if _menu_button.icon == null:
		_menu_button.text = "..."
	_apply_skin()


## Textured panels and buttons from the UI art pack, when present (see UiSkin).
func _apply_skin() -> void:
	UiSkin.apply_panel(_top_bar, UiSkin.BAR_PANEL, 56.0, UiSkin.BAR_PADDING, 42.0)
	UiSkin.apply_panel(_bottom_bar, UiSkin.BAR_PANEL, 56.0, UiSkin.BAR_PADDING, 42.0)
	for pair: Array in [[_build_tab, &"build"], [_upgrade_tab, &"upgrade"], [_orders_tab, &"orders"]]:
		var art := UiSkin.tab_texture(pair[1])
		if art != null:
			(pair[0] as Button).icon = art
			(pair[0] as Button).add_theme_constant_override(&"icon_max_width", 64)
	if UiSkin.apply_art_button(_menu_button, UiSkin.BUTTON_SETTINGS):
		_menu_button.custom_minimum_size = Vector2(60, 60)
	if UiSkin.apply_art_button(_close_button, UiSkin.BUTTON_CLOSE):
		_close_button.custom_minimum_size = Vector2(72, 72)
	for control: Control in [_sheet, _toast]:
		UiSkin.apply_panel(control, UiSkin.MENU_PANEL, UiSkin.MENU_MARGIN, UiSkin.MENU_PADDING)
	UiSkin.apply_progress(_order_bar)


# --- Updates ------------------------------------------------------------------------------

func _refresh() -> void:
	if _game == null:
		return
	_refresh_order()
	_refresh_floor_nav()
	if _combo_label.visible and _game.combo.count >= COMBO_VISIBLE_FROM:
		_combo_label.text = tr("COMBO") % _game.combo.count
	_sheet.rebuild()
	_update_badges()
	_update_hint()


func _refresh_order() -> void:
	var orders := _game.orders
	if orders.definition == null:
		return
	if _order_bar.max_value != orders.get_target():
		# Another order: its bar starts empty instead of sliding between two scales.
		_order_bar.value = 0.0
		_order_bar.max_value = orders.get_target()
	_fill_order_bar(orders.progress)
	var text := tr(orders.definition.short_label)
	if orders.all_done:
		text = tr("ORDER_DONE_SHORT" if orders.get_sequence().size() == 1 else "ORDERS_ALL_DONE")
	elif not orders.definition.is_state_goal():
		text = "%s %d/%d" % [text, orders.progress, orders.get_target()]
	_order_label.text = text
	_update_hint()
	_update_sheet()


## Counters and prices on the open page; the cards themselves are rebuilt only by _refresh(), so a
## sale never replaces a button under the player's finger.
func _update_sheet() -> void:
	if is_sheet_open():
		_sheet.update_cards()


## The bar slides to its new value instead of jumping.
func _fill_order_bar(target: float) -> void:
	if _bar_tween != null:
		_bar_tween.kill()
	if is_equal_approx(_order_bar.value, target):
		return
	_bar_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_bar_tween.tween_property(_order_bar, "value", target, ORDER_FILL_TIME)


func _on_gold_changed(gold: int, change: int) -> void:
	_gold_label.text = str(gold)
	if change > 0:
		if _coin_tween != null:
			_coin_tween.kill()
		_coin_icon.scale = Vector2(1.25, 1.25)
		_coin_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_coin_tween.tween_property(_coin_icon, "scale", Vector2.ONE, 0.2)
	_update_sheet()
	_update_badges()
	_update_hint()


func _update_badges() -> void:
	var build_ready := _next_build_hint() != ""
	var upgrade_ready := _next_upgrade_hint() != ""
	_build_tab.theme_type_variation = &"TabButtonAlert" if build_ready else &"TabButton"
	var build_art := UiSkin.tab_texture(&"build_alert" if build_ready else &"build")
	if build_art != null:
		_build_tab.icon = build_art
	_upgrade_tab.theme_type_variation = &"TabButtonAlert" if upgrade_ready else &"TabButton"


## One short line that always tells the next goal. The first sort is taught by the wordless
## TutorialGuide, so no text is shown while it runs.
func _update_hint() -> void:
	var text := ""
	if not _game.factory.is_tutorial_active():
		text = _goal_hint()
		if text.is_empty():
			text = _next_build_hint()
		if text.is_empty():
			text = _next_upgrade_hint()
	var side := HINT_SIDE if _floor_nav.visible or _combo_label.visible else 16.0
	_hint_label.offset_left = side
	_hint_label.offset_right = -side
	var width := get_viewport().get_visible_rect().size.x - _margins.x - _margins.z - side * 2.0
	_hint_label.add_theme_font_size_override(&"font_size",
			BuildSlot.fit_font_size(_hint_label.get_theme_font(&"font"), text, HINT_FONT_SIZE, width))
	_hint_label.text = text
	_hint_label.visible = not text.is_empty()


## What the active order needs next: "Build: X" when affordable, "Goal: X, 250 gold" while saving, or
## what to do. "" when all orders are done.
func _goal_hint() -> String:
	var orders := _game.orders
	if orders.definition == null or orders.all_done:
		return ""
	var order := orders.definition
	var key := "HINT_BUILD"
	var target: Resource = null
	match StringName(order.goal):
		OrderDefinition.BUILD:
			target = _game.data.machines.get(order.target_id)
		OrderDefinition.UPGRADE:
			target = _game.data.upgrades.get(order.target_id)
			key = "HINT_UPGRADE"
		OrderDefinition.UNLOCK_FLOOR:
			target = _game.data.floors.get(order.target_id)
			key = "HINT_OPEN"
		OrderDefinition.SELL, OrderDefinition.PRODUCE:
			var maker := _game.data.machine_producing(order.target_id)
			if maker != null and not _game.floors.has_machine(maker.id):
				target = maker
			elif _forge_is_starving(maker):
				return tr("HINT_ROUTING")
	if target == null:
		return tr(order.description)
	if _game.economy.can_afford(target.cost):
		return tr(key) % tr(target.display_name)
	return tr("HINT_GOAL") % [tr(target.display_name), target.cost]


## The order needs a machine fed by the ingot transfer, but the ingots are being sold.
func _forge_is_starving(maker: MachineDefinition) -> bool:
	var transfer := _game.floors.transfer
	return maker != null and maker.recipe.uses(transfer.resource_id) \
			and transfer.mode == ResourceTransfer.Mode.SELL and transfer.stored == 0


## Something that can be built or opened with the current gold, or "".
func _next_build_hint() -> String:
	for floor_id in _game.floors.open_ids():
		for def in _game.data.machines_of_floor(floor_id):
			if _game.can_build(def.id):
				return tr("HINT_BUILD") % tr(def.display_name)
	for def in _game.data.floors_in_order():
		if _game.can_open_floor(def.id):
			return tr("HINT_OPEN") % tr(def.display_name)
	return ""


func _next_upgrade_hint() -> String:
	for def in _game.data.upgrades_by_cost():
		if _game.is_upgrade_unlocked(def.id) and not _game.has_upgrade(def.id) and _game.economy.can_afford(def.cost):
			return tr("HINT_UPGRADE") % tr(def.display_name)
	return ""


# --- Floors -------------------------------------------------------------------------------

## One small button per open floor; hidden while there is only one.
func _refresh_floor_nav() -> void:
	for def in _game.data.floors_in_order():
		if not _game.floors.is_open(def.id):
			continue
		if not _floor_buttons.has(def.id):
			_floor_buttons[def.id] = _make_floor_button(def)
		_floor_buttons[def.id].set_pressed_no_signal(def.id == _game.floors.shown_id)
	_floor_nav.visible = _floor_buttons.size() > 1


func _make_floor_button(def: FloorDefinition) -> Button:
	var button := Button.new()
	button.name = "Floor%d" % def.index
	button.toggle_mode = true
	button.theme_type_variation = &"TabButton"
	button.custom_minimum_size = Vector2(66, 62)
	button.icon = Art.texture(def.icon_path)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if button.icon == null:
		button.text = str(def.index)
	button.pressed.connect(func() -> void:
		sfx.emit(&"click")
		close_sheet()
		_game.floors.show_floor(def.id)
		_refresh_floor_nav())
	_floor_nav.add_child(button)
	return button


# --- Combo --------------------------------------------------------------------------------

func _on_combo_changed(count: int) -> void:
	if count < COMBO_VISIBLE_FROM:
		return  # _on_combo_ended hides the counter
	_combo_label.text = tr("COMBO") % count
	_combo_label.modulate = Color.WHITE
	if not _combo_label.visible:
		_combo_label.visible = true
		_update_hint()
	_pop_combo(1.12)


func _on_combo_milestone(count: int, reward: int) -> void:
	_combo_label.text = tr("COMBO_BONUS") % [count, reward]
	_combo_label.modulate = Color(1, 0.8, 0.35)
	_pop_combo(1.3)


## End of a series: the counter turns red and fades out.
func _on_combo_ended(_count: int) -> void:
	if _combo_tween != null:
		_combo_tween.kill()
	_combo_label.scale = Vector2.ONE
	_combo_label.modulate = Color(1, 0.5, 0.4)
	_combo_tween = create_tween()
	_combo_tween.tween_property(_combo_label, "modulate:a", 0.0, 0.6)
	_combo_tween.tween_callback(func() -> void:
		_combo_label.visible = false
		_update_hint())


func _pop_combo(size: float) -> void:
	if _combo_tween != null:
		_combo_tween.kill()
	_combo_label.pivot_offset = Vector2(_combo_label.size.x, _combo_label.size.y * 0.5)
	_combo_label.scale = Vector2.ONE * size
	_combo_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE, 0.3)


# --- Toast --------------------------------------------------------------------------------

func _on_order_completed(order: OrderDefinition) -> void:
	_queue_toast(tr("TOAST_ORDER") % order.reward)


func _on_floor_opened(floor_id: StringName) -> void:
	var tip: String = _game.data.floors[floor_id].tip
	if tip != "":
		_queue_toast(tr(tip), true)


## Several messages can come at once (orders finished early): they are shown one by one.
func _queue_toast(text: String, is_tip := false) -> void:
	if _toast.visible:
		_toast_queue.append([text, is_tip])
	else:
		_show_toast(text, is_tip)


func _show_toast(text: String, is_tip := false) -> void:
	_tip_visible = is_tip
	_toast_label.theme_type_variation = &"HintLabel" if is_tip else &"TitleLabel"
	_toast_label.text = text
	_place_toast(is_tip)
	_toast.visible = true
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2(0.5, 0.5)
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(TIP_TIME if is_tip else (TOAST_TIME if _toast_queue.is_empty() else 1.0))
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(_close_toast)
	if not is_tip:
		_toast_burst.position = _toast.get_global_rect().get_center()
		_toast_burst.restart()


## Messages pop up in the middle. The tip sits above the bottom bar, so the bins it talks about stay visible.
func _place_toast(is_tip: bool) -> void:
	_toast.anchor_top = 1.0 if is_tip else 0.42
	_toast.anchor_bottom = _toast.anchor_top
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN if is_tip else Control.GROW_DIRECTION_BOTH
	var bottom := -(EDGE + BOTTOM_BAR_HEIGHT + PLAY_GAP)
	_toast.offset_top = bottom if is_tip else -70.0
	_toast.offset_bottom = bottom if is_tip else 70.0
	_toast.offset_left = -230.0
	_toast.offset_right = 230.0


func _close_toast() -> void:
	_toast.visible = false
	_tip_visible = false
	_show_next_toast()


## The tip waits until the menu is closed.
func _show_next_toast() -> void:
	if _toast.visible or _toast_queue.is_empty() or (_toast_queue[0][1] and is_sheet_open()):
		return
	_show_toast.callv(_toast_queue.pop_front())


func _close_tip() -> void:
	if _tip_visible:
		_toast_tween.kill()
		_close_toast()


# --- Tabs ---------------------------------------------------------------------------------

func _on_tab_pressed(sheet: Sheet) -> void:
	sfx.emit(&"click")
	if _sheet.page == sheet:
		close_sheet()
	else:
		open_sheet(sheet)
		if sheet == Sheet.BUILD:
			build_menu_opened.emit("tab")


func _on_field_tapped() -> void:
	_close_tip()
	if is_sheet_open():
		close_sheet()


func _sync_tabs() -> void:
	_build_tab.set_pressed_no_signal(_sheet.page == Sheet.BUILD)
	_upgrade_tab.set_pressed_no_signal(_sheet.page == Sheet.UPGRADE)
	_orders_tab.set_pressed_no_signal(_sheet.page == Sheet.ORDERS)
