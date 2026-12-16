class_name ComboTracker
extends RefCounted
## Counts manual correct sorts in a row and pays a bonus at fixed counts. Each bonus is paid once per
## series; after the last one the count goes on without rewards. Switched off in the balance.

signal changed(count: int)
signal milestone(count: int, reward: int)
## A series of two or more was broken.
signal ended(count: int)

var count := 0
var enabled := true

var _rewards: Dictionary[int, int] = {}
var _economy: EconomyManager


func _init(economy: EconomyManager, rewards: Dictionary[int, int], is_enabled := true) -> void:
	_economy = economy
	_rewards = rewards
	enabled = is_enabled


func record_success() -> void:
	if not enabled:
		return
	count += 1
	changed.emit(count)
	if _rewards.has(count):
		_economy.add(_rewards[count], false)
		milestone.emit(count, _rewards[count])


## Wrong bin or a missed item.
func break_series() -> void:
	if count == 0:
		return
	var last := count
	count = 0
	if last > 1:
		ended.emit(last)
	changed.emit(0)
