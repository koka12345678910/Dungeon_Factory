class_name GameData
extends RefCounted
## All static game data, loaded from data/. Adding a resource or machine = adding a .tres file.

const RESOURCES_DIR := "res://data/resources/"
const MACHINES_DIR := "res://data/machines/"
const BALANCE_DIR := "res://data/balance/"
const PROFILES_DIR := "res://data/balance/profiles/"
const PROFILE_ARG := "--balance="

var resources: Dictionary[StringName, ResourceDefinition] = {}
var machines: Dictionary[StringName, MachineDefinition] = {}
var upgrades: Dictionary[StringName, UpgradeDefinition] = {}
var orders: Dictionary[StringName, OrderDefinition] = {}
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
	for res in _load_all(BALANCE_DIR):
		if res is BalanceConfig:
			if data.balance != null:
				push_warning("GameData: more than one BalanceConfig in %s; keep one, use profiles/ for variants." % BALANCE_DIR)
				continue
			data.balance = (res as BalanceConfig).duplicate()
		elif res is UpgradeDefinition:
			data.upgrades[res.id] = res
		elif res is OrderDefinition:
			data.orders[res.id] = res
	if data.balance == null:
		push_error("GameData: no BalanceConfig found in %s, using defaults." % BALANCE_DIR)
		data.balance = BalanceConfig.new()
	if profile_name == "":
		profile_name = _profile_from_command_line()
	if profile_name != "":
		data.balance.profile = load_profile(profile_name)
	data._apply_profile_costs()
	return data


static func load_profile(profile_name: String) -> BalanceProfile:
	var path := PROFILES_DIR + profile_name.trim_suffix(".tres") + ".tres"
	var profile: BalanceProfile = load(path) if ResourceLoader.exists(path) else null
	if profile == null:
		push_warning("GameData: balance profile '%s' not found; using base values." % profile_name)
	return profile


func profile_id() -> StringName:
	return balance.profile.id if balance.profile != null else &"base"


## Machines sorted by price (cheapest first), for the Build menu.
func machines_by_cost() -> Array[MachineDefinition]:
	var list: Array[MachineDefinition] = []
	list.assign(machines.values())
	list.sort_custom(func(a: MachineDefinition, b: MachineDefinition) -> bool: return a.cost < b.cost)
	return list


func first_order() -> OrderDefinition:
	return orders.get(balance.first_order_id)


## Copies (never edits the cached .tres) of every definition whose cost the profile overrides.
func _apply_profile_costs() -> void:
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
