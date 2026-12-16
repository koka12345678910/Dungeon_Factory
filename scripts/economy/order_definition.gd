class_name OrderDefinition
extends Resource
## One order of the sequence: a goal, how much of it, and a one-time gold reward.

const MANUAL_SORT := &"manual_sort_count"
const SELL := &"sell_resource"
const PRODUCE := &"produce_resource"
const BUILD := &"build_machine"
const UPGRADE := &"purchase_upgrade"
const UNLOCK_FLOOR := &"unlock_floor"
## Goals that are a state of the game (done or not) instead of a counter.
const STATE_GOALS: Array[StringName] = [BUILD, UPGRADE, UNLOCK_FLOOR]

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
## Short text for the top bar, e.g. "Ingots".
@export var short_label := ""
@export_enum("manual_sort_count", "sell_resource", "produce_resource", "build_machine", "purchase_upgrade", "unlock_floor") \
		var goal: String = "sell_resource"
## Resource, machine, upgrade or floor id (not used by manual_sort_count).
@export var target_id: StringName
@export var amount := 1
@export var reward := 30


func is_state_goal() -> bool:
	return STATE_GOALS.has(StringName(goal))
