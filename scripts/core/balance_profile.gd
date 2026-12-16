class_name BalanceProfile
extends Resource
## A named set of balance overrides for playtests. BalanceConfig.profile selects the active one;
## running the game with `-- --balance=<file name>` picks another file from data/balance/profiles/.
## Values not listed here keep the numbers in the base data files.

@export var id: StringName
@export_multiline var notes := ""
## Replaces BalanceConfig.starting_gold when >= 0.
@export var starting_gold := -1
## Machine or upgrade id -> cost.
@export var costs: Dictionary[StringName, int] = {}
