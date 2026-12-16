class_name BalanceProfile
extends Resource
## A named set of balance overrides for playtests. BalanceConfig.profile selects the active one;
## running the game with `-- --balance=<file name>` picks another file from data/balance/profiles/.
## Values not listed here keep the numbers in the base data files.

@export var id: StringName
@export_multiline var notes := ""
## Replaces BalanceConfig.starting_gold when >= 0.
@export var starting_gold := -1
## Machine, upgrade or floor id -> cost. Wins over the cost inside `upgrades`.
@export var costs: Dictionary[StringName, int] = {}
## Resource id -> sell price.
@export var prices: Dictionary[StringName, int] = {}
## Upgrades that replace the base ones with the same id (other effect, text or value).
@export var upgrades: Array[UpgradeDefinition] = []
## Replaces BalanceConfig.order_sequence when not empty.
@export var orders: Array[StringName] = []
## false switches the sorting combo off.
@export var combo_enabled := true
