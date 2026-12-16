class_name EconomyManager
extends RefCounted
## The only owner of the player's gold. Integer gold, never negative.
## Time advances through tick() from the fixed-step simulation, so income stats are FPS independent.

signal gold_changed(gold: int, change: int)

var gold: int:
	get:
		return _gold

var _gold := 0
var _clock := 0.0
var _income_window := 10.0
## x = simulation time, y = amount. Only sales are counted as income.
var _income_events: Array[Vector2] = []


func _init(starting_gold := 0, income_window := 10.0) -> void:
	_gold = maxi(starting_gold, 0)
	_income_window = maxf(income_window, 1.0)


func can_afford(cost: int) -> bool:
	return cost >= 0 and _gold >= cost


## Adds gold. `is_income` = counts toward the income-per-second display.
func add(amount: int, is_income := true) -> void:
	if amount <= 0:
		return
	_gold += amount
	if is_income:
		_income_events.append(Vector2(_clock, amount))
	gold_changed.emit(_gold, amount)


## Spends gold if the player has enough. Returns false (and changes nothing) otherwise.
func try_spend(cost: int) -> bool:
	if not can_afford(cost):
		return false
	if cost == 0:
		return true
	_gold -= cost
	gold_changed.emit(_gold, -cost)
	return true


## Used when loading a save.
func set_gold(value: int) -> void:
	var new_gold := maxi(value, 0)
	var change := new_gold - _gold
	_gold = new_gold
	gold_changed.emit(_gold, change)


func tick(delta: float) -> void:
	_clock += delta
	var cutoff := _clock - _income_window
	while not _income_events.is_empty() and _income_events[0].x < cutoff:
		_income_events.pop_front()


func get_income_per_second() -> float:
	var span := minf(_clock, _income_window)
	if span < 1.0:
		return 0.0
	var total := 0.0
	for event in _income_events:
		total += event.y
	return total / span
