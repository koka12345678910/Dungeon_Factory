class_name ConveyorController
extends Node2D
## Moves ResourceItems along a fixed polyline. Distance based and stepped with a fixed delta,
## so the result does not depend on FPS. No physics bodies, no collisions: only a minimum
## spacing rule between consecutive items.

## Belt path in factory-local coordinates (this node should sit at the factory origin).
@export var points := PackedVector2Array([Vector2(288, 172), Vector2(288, 648)])
@export var belt_width := 88.0

var speed := 60.0
var spacing := 72.0
var length := 0.0
## Items on the belt, front (furthest along) first.
var items: Array[ResourceItem] = []
## Items cannot move past this distance (the tutorial parks its first item here). INF = free.
var hold_at := INF

var _segment_lengths := PackedFloat32Array()
## Each entry: {"distance": float, "callback": Callable(item)}.
var _checkpoints: Array[Dictionary] = []
var _feed_belts: Array[PackedVector2Array] = []
var _scroll := 0.0


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_rebuild_lengths()


func configure(travel_time: float, item_spacing: float) -> void:
	_rebuild_lengths()
	speed = length / maxf(travel_time, 0.1)
	spacing = item_spacing


## Factory-local position at `distance` along the belt.
func point_at(distance: float) -> Vector2:
	var remaining := clampf(distance, 0.0, length)
	for i in _segment_lengths.size():
		var segment := _segment_lengths[i]
		if remaining <= segment or i == _segment_lengths.size() - 1:
			var t := remaining / segment if segment > 0.0 else 0.0
			return position + points[i].lerp(points[i + 1], t)
		remaining -= segment
	return position + points[points.size() - 1]


## Distance along the belt of the point closest to a factory-local position.
func distance_of(factory_point: Vector2) -> float:
	var local := factory_point - position
	var best := INF
	var best_distance := 0.0
	var travelled := 0.0
	for i in _segment_lengths.size():
		var closest := Geometry2D.get_closest_point_to_segment(local, points[i], points[i + 1])
		var gap := closest.distance_to(local)
		if gap < best:
			best = gap
			best_distance = travelled + points[i].distance_to(closest)
		travelled += _segment_lengths[i]
	return best_distance


func can_accept_new_item() -> bool:
	return items.is_empty() or items.back().distance >= spacing


func add_item(item: ResourceItem) -> void:
	item.state = ResourceItem.State.ON_CONVEYOR
	item.distance = 0.0
	item.sim_position = point_at(0.0)
	items.append(item)


func remove_item(item: ResourceItem) -> void:
	items.erase(item)


## Calls `callback(item)` once whenever an item crosses `distance` (used by the auto sorter).
func add_checkpoint(distance: float, callback: Callable) -> void:
	_checkpoints.append({"distance": distance, "callback": callback})


## A short decorative belt, e.g. from a bin into the smelter.
func add_feed_belt(from: Vector2, to: Vector2) -> void:
	_feed_belts.append(PackedVector2Array([from - position, to - position]))
	queue_redraw()


## Advances all items. Returns the items that reached the end of the belt during this step.
func step(delta: float) -> Array[ResourceItem]:
	var finished: Array[ResourceItem] = []
	var limit := hold_at
	# Iterate over a copy: checkpoint callbacks may take items off the belt.
	var snapshot: Array[ResourceItem] = items.duplicate()
	for item in snapshot:
		if item.state != ResourceItem.State.ON_CONVEYOR:
			continue
		var old_distance := item.distance
		item.distance = maxf(old_distance, minf(old_distance + speed * delta, limit))
		item.sim_position = point_at(item.distance)
		for checkpoint in _checkpoints:
			if old_distance < checkpoint.distance and item.distance >= checkpoint.distance:
				(checkpoint.callback as Callable).call(item)
				if item.state != ResourceItem.State.ON_CONVEYOR:
					break
		if item.state != ResourceItem.State.ON_CONVEYOR:
			continue
		limit = item.distance - spacing
		if item.distance >= length:
			finished.append(item)
	var remaining: Array[ResourceItem] = []
	for item in items:
		if item.state == ResourceItem.State.ON_CONVEYOR and not finished.has(item):
			remaining.append(item)
	items = remaining
	return finished


func _process(delta: float) -> void:
	# Wraps at a period both the procedural slats and any tile length divide well enough.
	_scroll = fposmod(_scroll + speed * delta, 1000000.0)
	queue_redraw()


func _draw() -> void:
	for feed in _feed_belts:
		BeltPainter.draw_belt(self, feed[0], feed[1], 56.0, _scroll)
	for i in points.size() - 1:
		BeltPainter.draw_belt(self, points[i], points[i + 1], belt_width, _scroll)


func _rebuild_lengths() -> void:
	_segment_lengths.clear()
	length = 0.0
	for i in points.size() - 1:
		var segment := points[i].distance_to(points[i + 1])
		_segment_lengths.append(segment)
		length += segment
