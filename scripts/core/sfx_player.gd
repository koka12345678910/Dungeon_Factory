class_name SfxPlayer
extends Node
## Sound hook. play(&"sell") plays res://assets/audio/sell.ogg (or .wav / .mp3) if it exists.
## Missing files are silently ignored, so sounds can be dropped in later without code changes.
## Events used: select, sort_ok, sort_error, sell, build, upgrade, order_complete, click.
##
## Mixing rules: different events play at the same time (VOICES of them), the same event never
## overlaps with itself (its voice restarts) and repeats faster than its interval are dropped.
## With VOICE_VOLUME_DB the four loudest delivered files together still stay below 0 dBFS.

const AUDIO_DIR := "res://assets/audio/"
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]
const VOICES := 4
const VOICE_VOLUME_DB := -1.0
## Seconds between two starts of the same sound.
const DEFAULT_INTERVAL := 0.08
const INTERVALS: Dictionary[StringName, float] = {&"sell": 0.12, &"sort_error": 0.15}

## Off = nothing plays (player setting).
var enabled := true:
	set(value):
		enabled = value
		if not value:
			for player in _players:
				player.stop()

var _streams: Dictionary[StringName, AudioStream] = {}
var _players: Array[AudioStreamPlayer] = []
var _events: Array[StringName] = []
var _started_ms: Array[int] = []
var _last_start_ms: Dictionary[StringName, int] = {}


func _ready() -> void:
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.volume_db = VOICE_VOLUME_DB
		add_child(player)
		_players.append(player)
		_events.append(&"")
		_started_ms.append(0)


## Returns true if the sound was started.
func play(event: StringName, now_ms := -1) -> bool:
	if not enabled or _players.is_empty():
		return false
	var stream := _find_stream(event)
	if stream == null:
		return false
	if now_ms < 0:
		now_ms = Time.get_ticks_msec()
	if now_ms - _last_start_ms.get(event, -1000000) < int(INTERVALS.get(event, DEFAULT_INTERVAL) * 1000.0):
		return false
	_last_start_ms[event] = now_ms
	var voice := _pick_voice(event)
	var player := _players[voice]
	_events[voice] = event
	_started_ms[voice] = now_ms
	player.stream = stream
	player.pitch_scale = randf_range(0.95, 1.05)
	player.play()
	return true


## Events currently assigned to a voice that is still playing.
func playing_events() -> Array[StringName]:
	var list: Array[StringName] = []
	for i in _players.size():
		if _players[i].playing:
			list.append(_events[i])
	return list


## The voice already used by this event, else a silent one, else the one started longest ago.
func _pick_voice(event: StringName) -> int:
	var same := _events.find(event)
	if same >= 0:
		return same
	for i in _players.size():
		if not _players[i].playing:
			return i
	var oldest := 0
	for i in range(1, _players.size()):
		if _started_ms[i] < _started_ms[oldest]:
			oldest = i
	return oldest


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
