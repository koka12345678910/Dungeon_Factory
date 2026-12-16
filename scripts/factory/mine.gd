class_name Mine
extends Node2D
## Produces one resource every `interval` seconds at the start of the belt.
## If the belt entrance is occupied it waits instead of stacking items.

const TEXTURE := "res://assets/machines/mine.png"

@export var display_size := Vector2(200, 180)

var interval := 1.5

var _timer := 0.0
var _rng := RandomNumberGenerator.new()
var _weights: Dictionary[StringName, float] = {}
var _sequence: Array[StringName] = []
var _sequence_index := 0
var _tween: Tween


func configure(balance: BalanceConfig) -> void:
	interval = balance.mine_interval
	_weights = balance.spawn_weights
	set_sequence(balance.forced_sequence)
	if balance.random_seed != 0:
		_rng.seed = balance.random_seed
	else:
		_rng.randomize()


## Reproducible random picks (tests, debugging).
func set_seed(value: int) -> void:
	_rng.seed = value


## These resources are produced first, in order; random picks resume afterwards.
func set_sequence(sequence: Array[StringName]) -> void:
	_sequence = sequence.duplicate()
	_sequence_index = 0


## Starts a fresh interval (used when an item is spawned outside the normal rhythm).
func restart_timer() -> void:
	_timer = 0.0


## Advances the timer. Returns the id of the resource to spawn now, or &"" if none.
func step(delta: float, exit_free: bool) -> StringName:
	_timer += delta
	if _timer < interval:
		return &""
	if not exit_free:
		_timer = interval
		return &""
	_timer -= interval
	_play_bump()
	return _pick_resource()


func _pick_resource() -> StringName:
	if _sequence_index < _sequence.size():
		_sequence_index += 1
		return _sequence[_sequence_index - 1]
	var total := 0.0
	for weight: float in _weights.values():
		total += weight
	var roll := _rng.randf() * total
	for id: StringName in _weights:
		roll -= _weights[id]
		if roll < 0.0:
			return id
	return _weights.keys().back() if not _weights.is_empty() else &""


func _draw() -> void:
	Art.draw_sprite(self, TEXTURE, Vector2.ZERO, display_size, Color("6b5a7a"), tr("PLACEHOLDER_MINE"))


func _play_bump() -> void:
	if not is_visible_in_tree():
		return
	if _tween != null:
		_tween.kill()
	scale = Vector2(1.05, 0.95)
	_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.25)
