class_name GameSettings
extends RefCounted
## Player preferences (sound, language) in user://settings.cfg. Kept apart from the save file,
## so "Reset progress" does not change them.

const DEFAULT_PATH := "user://settings.cfg"
const LANGUAGES: Array[String] = ["en", "ru"]
const FALLBACK_LANGUAGE := "en"

var path: String
var sound_enabled := true
## Chosen language code, or "" to follow the system language.
var language := ""


func _init(settings_path := DEFAULT_PATH) -> void:
	path = settings_path


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	sound_enabled = bool(file.get_value("audio", "sound_enabled", true))
	language = str(file.get_value("general", "language", ""))


func save_settings() -> void:
	var file := ConfigFile.new()
	file.set_value("audio", "sound_enabled", sound_enabled)
	file.set_value("general", "language", language)
	var error := file.save(path)
	if error != OK:
		push_warning("GameSettings: cannot write %s (%s)." % [path, error_string(error)])


## The language to use now.
func locale() -> String:
	return pick_language(language, OS.get_locale_language())


## Saved choice if supported, else the system language if supported, else English.
static func pick_language(chosen: String, system: String) -> String:
	if LANGUAGES.has(chosen):
		return chosen
	return system if LANGUAGES.has(system) else FALLBACK_LANGUAGE
