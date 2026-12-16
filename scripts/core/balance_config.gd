class_name BalanceConfig
extends Resource
## Global tuning numbers. Edit data/balance/balance.tres instead of touching scripts.
## Playtest variants live in data/balance/profiles/ (BalanceProfile) and override a few values.

@export var starting_gold := 100
## Active playtest profile (optional). Overrides starting gold and machine/upgrade costs.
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
@export var first_order_id: StringName = &""


func get_starting_gold() -> int:
	if profile != null and profile.starting_gold >= 0:
		return profile.starting_gold
	return starting_gold


## Cost of a machine or upgrade: the profile's value if it has one, else the base data value.
func cost_of(id: StringName, base_cost: int) -> int:
	if profile != null and profile.costs.has(id):
		return profile.costs[id]
	return base_cost
