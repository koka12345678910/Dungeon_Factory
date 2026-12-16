class_name SaveManager
extends RefCounted
## Local save (one JSON file in user://). What is stored is decided by GameState.
##
## Writes never destroy the existing save:
##   1. the new state is written to <save>.tmp and read back to verify it;
##   2. the current save, if it is valid, is copied to <save>.bak;
##   3. <save>.tmp atomically replaces <save> (rename overwrites in one step).
## If any step fails the previous save stays in place. Loading falls back to the backup
## (or to a verified temp file if a crash happened between steps) when the save is damaged.

const FORMAT_VERSION := 3

var path: String
## Test hook: &"write" or &"rename" makes that step fail, to exercise the recovery paths.
var simulate_failure: StringName = &""
## Which file the last load_state() used: "save", "temp", "backup" or "" (none).
var last_loaded_from := ""


func _init(save_path := "user://savegame.json") -> void:
	path = save_path


func temp_path() -> String:
	return path + ".tmp"


func backup_path() -> String:
	return path + ".bak"


func save(state: Dictionary) -> bool:
	var data := state.duplicate(true)
	data["version"] = FORMAT_VERSION
	var text := JSON.stringify(data, "\t")
	if not _write_verified(temp_path(), text):
		push_warning("SaveManager: could not write %s; previous save kept." % temp_path())
		_remove(temp_path())
		return false
	if not _read_valid(path).is_empty():
		var copy_error := DirAccess.copy_absolute(path, backup_path())
		if copy_error != OK:
			push_warning("SaveManager: backup copy failed (%s)." % error_string(copy_error))
	var rename_error := FAILED if simulate_failure == &"rename" else DirAccess.rename_absolute(temp_path(), path)
	if rename_error != OK:
		push_warning("SaveManager: could not replace %s (%s); previous save kept." % [path, error_string(rename_error)])
		_remove(temp_path())
		if not FileAccess.file_exists(path) and FileAccess.file_exists(backup_path()):
			DirAccess.copy_absolute(backup_path(), path)
		return false
	return true


## Returns the saved state, or {} when there is no usable save.
func load_state() -> Dictionary:
	last_loaded_from = ""
	var candidates := [[path, "save"], [backup_path(), "backup"]]
	if not FileAccess.file_exists(path):
		# Crash after the temp file was verified but before it replaced the save.
		candidates.insert(0, [temp_path(), "temp"])
	for candidate: Array in candidates:
		var state := _read_valid(candidate[0])
		if state.is_empty():
			continue
		last_loaded_from = candidate[1]
		if candidate[1] != "save":
			push_warning("SaveManager: main save missing or damaged, restored from %s." % candidate[1])
		return state
	if FileAccess.file_exists(path):
		push_warning("SaveManager: %s is damaged and no backup is usable, starting fresh." % path)
	return {}


func delete() -> void:
	for file_path in [path, temp_path(), backup_path()]:
		_remove(file_path)


func _write_verified(file_path: String, text: String) -> bool:
	if simulate_failure == &"write":
		return false
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return FileAccess.get_file_as_string(file_path) == text


func _read_valid(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK or not json.data is Dictionary:
		return {}
	var parsed: Dictionary = json.data
	match int(parsed.get("version", 0)):
		FORMAT_VERSION:
			return parsed
		2:
			return GameState.migrate_v2(parsed)
		1:
			return GameState.migrate_v2(GameState.migrate_v1(parsed))
	return {}


func _remove(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
