class_name SfxPlayer
extends Node
## Sound hook. play(&"sell") plays res://assets/audio/sell.ogg (or .wav / .mp3) if it exists.
## Missing files are silently ignored, so sounds can be dropped in later without code changes.
## Events used: select, sort_ok, sort_error, sell, build, upgrade, order_complete, click.

const AUDIO_DIR := "res://assets/audio/"
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]
const VOICES := 4

var _streams: Dictionary[StringName, AudioStream] = {}
var _players: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)


func play(event: StringName) -> void:
	var stream := _find_stream(event)
	if stream == null or _players.is_empty():
		return
	var player := _players[_next_voice]
	_next_voice = (_next_voice + 1) % _players.size()
	player.stream = stream
	player.pitch_scale = randf_range(0.95, 1.05)
	player.play()


func _find_stream(event: StringName) -> AudioStream:
	if _streams.has(event):
		return _streams[event]
	var found: AudioStream = null
	for extension in EXTENSIONS:
		var path := "%s%s.%s" % [AUDIO_DIR, event, extension]
		if ResourceLoader.exists(path):
			found = load(path) as AudioStream
			break
	_streams[event] = found
	return found
