class_name GameData
extends RefCounted
## All static game data, loaded from data/. Adding a resource or machine = adding a .tres file.

const RESOURCES_DIR := "res://data/resources/"
const MACHINES_DIR := "res://data/machines/"
const UPGRADES_DIR := "res://data/upgrades/"
const ORDERS_DIR := "res://data/orders/"
const FLOORS_DIR := "res://data/floors/"
const BALANCE_DIR := "res://data/balance/"
const PROFILES_DIR := "res://data/balance/profiles/"
const PROFILE_ARG := "--balance="

var resources: Dictionary[StringName, ResourceDefinition] = {}
var machines: Dictionary[StringName, MachineDefinition] = {}
var upgrades: Dictionary[StringName, UpgradeDefinition] = {}
var orders: Dictionary[StringName, OrderDefinition] = {}
var floors: Dictionary[StringName, FloorDefinition] = {}
var balance: BalanceConfig


## profile_name: file name in data/balance/profiles/ (without .tres) replacing the profile set in
## balance.tres. Empty = use the command line `-- --balance=<name>` if given, else balance.tres.
static func load_from_disk(profile_name := "") -> GameData:
	var data := GameData.new()
	for res in _load_all(RESOURCES_DIR):
		if res is ResourceDefinition:
			data.resources[res.id] = res
	for res in _load_all(MACHINES_DIR):
		if res is MachineDefinition:
			data.machines[res.id] = res
	for res in _load_all(UPGRADES_DIR):
		if res is UpgradeDefinition:
			data.upgrades[res.id] = res
	for res in _load_all(ORDERS_DIR):
		if res is OrderDefinition:
			data.orders[res.id] = res
	for res in _load_all(FLOORS_DIR):
		if res is FloorDefinition:
			data.floors[res.id] = res
	for res in _load_all(BALANCE_DIR):
		if res is BalanceConfig:
			if data.balance != null:
				push_warning("GameData: more than one BalanceConfig in %s; keep one, use profiles/ for variants." % BALANCE_DIR)
				continue
			data.balance = (res as BalanceConfig).duplicate()
	if data.balance == null:
		push_error("GameData: no BalanceConfig found in %s, using defaults." % BALANCE_DIR)
		data.balance = BalanceConfig.new()
	if profile_name == "":
		profile_name = _profile_from_command_line()
	if profile_name != "":
		data.balance.profile = load_profile(profile_name)
	data._apply_profile()
	return data


static func load_profile(profile_name: String) -> BalanceProfile:
	var path := PROFILES_DIR + profile_name.trim_suffix(".tres") + ".tres"
	var profile: BalanceProfile = load(path) if ResourceLoader.exists(path) else null
	if profile == null:
		push_warning("GameData: balance profile '%s' not found; using base values." % profile_name)
	return profile


func profile_id() -> StringName:
	return balance.profile.id if balance.profile != null else &"base"


## Machines of one floor sorted by price (cheapest first), for the Build menu.
func machines_of_floor(floor_id: StringName) -> Array[MachineDefinition]:
	var list: Array[MachineDefinition] = []
	var def: FloorDefinition = floors.get(floor_id)
	if def != null:
		for id in def.machine_ids:
			if machines.has(id):
				list.append(machines[id])
	list.sort_custom(func(a: MachineDefinition, b: MachineDefinition) -> bool: return a.cost < b.cost)
	return list


func upgrades_by_cost() -> Array[UpgradeDefinition]:
	var list: Array[UpgradeDefinition] = []
	list.assign(upgrades.values())
	list.sort_custom(func(a: UpgradeDefinition, b: UpgradeDefinition) -> bool: return a.cost < b.cost)
	return list


func floors_in_order() -> Array[FloorDefinition]:
	var list: Array[FloorDefinition] = []
	list.assign(floors.values())
	list.sort_custom(func(a: FloorDefinition, b: FloorDefinition) -> bool: return a.index < b.index)
	return list


func floor_of_machine(machine_id: StringName) -> StringName:
	for id in floors:
		if floors[id].machine_ids.has(machine_id):
			return id
	return &""


## The machine whose recipe makes this resource, or null.
func machine_producing(resource_id: StringName) -> MachineDefinition:
	for def: MachineDefinition in machines.values():
		if def.recipe != null and def.recipe.outputs.has(resource_id):
			return def
	return null


## The active order sequence; unknown ids are skipped with a warning.
func order_sequence() -> Array[OrderDefinition]:
	var list: Array[OrderDefinition] = []
	for id in balance.get_order_sequence():
		if orders.has(id):
			list.append(orders[id])
		else:
			push_warning("GameData: unknown order '%s' in the sequence." % id)
	return list


## Applies the profile to copies of the definitions, never to the cached .tres files.
func _apply_profile() -> void:
	if balance.profile != null:
		for upgrade in balance.profile.upgrades:
			upgrades[upgrade.id] = upgrade
		for id in balance.profile.prices:
			if resources.has(id):
				var copy := resources[id].duplicate() as ResourceDefinition
				copy.sell_price = balance.profile.prices[id]
				resources[id] = copy
	for id in machines:
		var cost := balance.cost_of(id, machines[id].cost)
		if cost != machines[id].cost:
			var copy := machines[id].duplicate() as MachineDefinition
			copy.cost = cost
			machines[id] = copy
	for id in upgrades:
		var cost := balance.cost_of(id, upgrades[id].cost)
		if cost != upgrades[id].cost:
			var copy := upgrades[id].duplicate() as UpgradeDefinition
			copy.cost = cost
			upgrades[id] = copy
	for id in floors:
		var cost := balance.cost_of(id, floors[id].cost)
		if cost != floors[id].cost:
			var copy := floors[id].duplicate() as FloorDefinition
			copy.cost = cost
			floors[id] = copy


static func _profile_from_command_line() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(PROFILE_ARG):
			return arg.substr(PROFILE_ARG.length())
	return ""


static func _load_all(dir: String) -> Array[Resource]:
	var result: Array[Resource] = []
	# list_directory() also works in exported builds, where files are remapped.
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with(".tres") or file.ends_with(".res"):
			var res := load(dir + file)
			if res != null:
				result.append(res)
	return result
