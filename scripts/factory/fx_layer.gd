class_name FxLayer
extends Node2D
## Cheap, bounded feedback effects: floating "+gold" text, small coin bursts and sparkles.
## Popups are drawn by this single node; bursts use small pools of one-shot emitters.

const MAX_POPUPS := 14
const POPUP_LIFETIME := 0.9
const EMITTER_POOL := 5
const COIN_ICON := "res://assets/ui/coin.png"
const SPARKLE_TEXTURE := "res://assets/vfx/sparkle_gold.png"
const SPARKLE_POOL := 3

var _popups: Array[Dictionary] = []
var _emitters: Array[CPUParticles2D] = []
var _next_emitter := 0
var _sparkles: Array[CPUParticles2D] = []
var _next_sparkle := 0


func _ready() -> void:
	for i in EMITTER_POOL:
		var emitter := make_coin_emitter(6)
		add_child(emitter)
		_emitters.append(emitter)
	for i in SPARKLE_POOL:
		var sparkle := _make_sparkle_emitter()
		add_child(sparkle)
		_sparkles.append(sparkle)


func popup_text(at: Vector2, text: String, color := Color(1, 0.86, 0.3), font_size := 32) -> void:
	if not is_visible_in_tree():
		return
	if _popups.size() >= MAX_POPUPS:
		_popups.pop_front()
	_popups.append({"position": at, "text": text, "color": color, "size": font_size, "age": 0.0})


func coin_burst(at: Vector2) -> void:
	if not is_visible_in_tree():
		return
	var emitter := _emitters[_next_emitter]
	_next_emitter = (_next_emitter + 1) % _emitters.size()
	emitter.position = at
	emitter.restart()


## Short star burst for a correct sort or a new machine.
func sparkle_burst(at: Vector2) -> void:
	if not is_visible_in_tree():
		return
	var emitter := _sparkles[_next_sparkle]
	_next_sparkle = (_next_sparkle + 1) % _sparkles.size()
	emitter.position = at
	emitter.restart()


## Drops everything that is still playing (the floor is being hidden).
func clear() -> void:
	_popups.clear()
	for emitter: CPUParticles2D in _emitters + _sparkles:
		emitter.restart()
		emitter.emitting = false
	queue_redraw()


static func _make_sparkle_emitter() -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.emitting = false
	emitter.one_shot = true
	emitter.amount = 8
	emitter.lifetime = 0.5
	emitter.explosiveness = 1.0
	emitter.spread = 180.0
	emitter.gravity = Vector2.ZERO
	emitter.initial_velocity_min = 90.0
	emitter.initial_velocity_max = 170.0
	emitter.damping_min = 120.0
	emitter.damping_max = 160.0
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	emitter.color_ramp = fade
	var star := Art.texture(SPARKLE_TEXTURE)
	if star != null:
		emitter.texture = star
		emitter.scale_amount_min = 0.35
		emitter.scale_amount_max = 0.6
	else:
		emitter.scale_amount_min = 5.0
		emitter.scale_amount_max = 8.0
		emitter.color = Color(1, 0.9, 0.45)
	return emitter


## One-shot coin particle emitter, shared with the HUD.
static func make_coin_emitter(amount: int) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.emitting = false
	emitter.one_shot = true
	emitter.amount = amount
	emitter.lifetime = 0.7
	emitter.explosiveness = 0.95
	emitter.direction = Vector2(0, -1)
	emitter.spread = 55.0
	emitter.initial_velocity_min = 150.0
	emitter.initial_velocity_max = 260.0
	emitter.gravity = Vector2(0, 650)
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	emitter.color_ramp = fade
	var coin := Art.texture(COIN_ICON)
	if coin != null:
		emitter.texture = coin
		emitter.scale_amount_min = 0.14
		emitter.scale_amount_max = 0.2
	else:
		emitter.scale_amount_min = 7.0
		emitter.scale_amount_max = 10.0
		emitter.color = Color(1, 0.8, 0.25)
	return emitter


func _process(delta: float) -> void:
	if _popups.is_empty():
		return
	for popup in _popups:
		popup.age += delta
	_popups.assign(_popups.filter(func(p: Dictionary) -> bool: return p.age < POPUP_LIFETIME))
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for popup in _popups:
		var t: float = popup.age / POPUP_LIFETIME
		var rise := 1.0 - pow(1.0 - t, 3.0)
		var alpha := 1.0 - t * t
		var size: int = popup.size
		var text: String = popup.text
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var at: Vector2 = popup.position + Vector2(-width * 0.5, -64.0 * rise)
		var color: Color = popup.color
		color.a = alpha
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8, Color(0.1, 0.05, 0.0, alpha))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
