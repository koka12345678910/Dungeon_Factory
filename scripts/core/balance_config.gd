class_name BalanceConfig
extends Resource
## Global tuning numbers. Edit data/balance/balance.tres instead of touching scripts.
## Playtest variants live in data/balance/profiles/ (BalanceProfile) and override a few values.

@export var starting_gold := 100
## Active playtest profile (optional). Overrides starting gold, costs, orders and combo.
@export var profile: BalanceProfile

@export_group("Mine")
## Seconds between two mined resources.
@export var mine_interval := 1.5
## resource id -> relative weight
@export var spawn_weights: Dictionary[StringName, float] = {}
## 0 = new random sequence every run; any other value = reproducible run.
@export var random_seed := 0
## For testing: these resources are mined first, in order, before random picks start.
@export var forced_sequence: Array[StringName] = []

@export_group("Tutorial")
## First resource of a brand-new game (predictable first sort). Empty = no tutorial.
@export var tutorial_resource: StringName = &""
## The tutorial item stops this many pixels down the belt and waits for the player.
@export var tutorial_hold_distance := 140.0

@export_group("Conveyor")
## Seconds an untouched item needs from the mine to the end of the belt.
@export var conveyor_travel_time := 7.5
## Minimum distance between two items on the belt, in pixels.
@export var item_spacing := 72.0
## Gold for an item that reaches the end of the belt unsorted.
@export var unsorted_sell_price := 1

@export_group("Economy")
## Income per second is averaged over this many seconds.
@export var income_window := 10.0
## Orders in the order they are given (ids from data/orders/).
@export var order_sequence: Array[StringName] = []

@export_group("Combo")
@export var combo_enabled := true
## Correct manual sorts in a row -> bonus gold.
@export var combo_rewards: Dictionary[int, int] = {}

@export_group("Second floor")
@export var transfer_resource: StringName = &"iron_ingot"
@export var transfer_capacity := 12


func get_starting_gold() -> int:
	if profile != null and profile.starting_gold >= 0:
		return profile.starting_gold
	return starting_gold


func get_order_sequence() -> Array[StringName]:
	return profile.orders if profile != null and not profile.orders.is_empty() else order_sequence


func is_combo_enabled() -> bool:
	return combo_enabled and (profile == null or profile.combo_enabled)


## Cost of a machine, upgrade or floor: the profile's value if it has one, else the base data value.
func cost_of(id: StringName, base_cost: int) -> int:
	if profile != null and profile.costs.has(id):
		return profile.costs[id]
	return base_cost
