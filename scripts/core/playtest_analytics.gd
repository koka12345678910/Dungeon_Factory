class_name PlaytestAnalytics
extends RefCounted
## Local playtest event log: one JSON object per line (JSONL) in user://analytics/events.jsonl.
## No network, no SDK, no personal data: no device ids, names, accounts, IP or location.
## Each line: {"event", "t" (seconds since session start), "session" (random id made at start),
## "version" (build), "gold", ...event values}. See docs/TECHNICAL_DESIGN.md for the event list.
## Every line is written and closed at once, so a killed app loses at most the event being written.
## "session_ended" may still be missing then: use the last line's "t" as the session length.
##
## Get the file from a test phone:
##   adb shell run-as <package> cat files/analytics/events.jsonl > events.jsonl

const DEFAULT_PATH := "user://analytics/events.jsonl"
## Largest text returned by read_log() (newest lines win): fits the Android clipboard.
const EXPORT_BYTES := 200_000
## When the log grows past this it is moved to events.old.jsonl (one previous file kept).
const MAX_BYTES := 2_000_000

var enabled := true
var path := DEFAULT_PATH
var session_id := ""
## Build version written into every event.
var build_version := ""
var session_open := false
## Events written in this session (for tests and the session summary).
var event_count := 0

var _start_ms := 0
## Extra values merged into every event (e.g. gold), supplied by the game.
var _context: Callable = Callable()


func _init(log_path := DEFAULT_PATH, is_enabled := true) -> void:
	path = log_path
	enabled = is_enabled


## Context callable returns a Dictionary added to every event (current gold etc.).
func set_context(provider: Callable) -> void:
	_context = provider


func start_session(params: Dictionary = {}) -> void:
	if session_id == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		session_id = "%08x%08x" % [rng.randi(), rng.randi()]
		_start_ms = Time.get_ticks_msec()
	session_open = true
	log_event(&"session_started", params)


func end_session(params: Dictionary = {}) -> void:
	if not session_open:
		return
	log_event(&"session_ended", params)
	session_open = false


func elapsed() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


func log_event(event: StringName, params: Dictionary = {}) -> void:
	if not enabled:
		return
	var record := {"event": String(event), "t": snappedf(elapsed(), 0.001), "session": session_id, "version": build_version}
	if _context.is_valid():
		record.merge(_context.call(), true)
	record.merge(params, true)
	if _append_line(JSON.stringify(record)):
		event_count += 1


## The log as text for export (previous file first), cut to the newest EXPORT_BYTES on a line
## boundary. Empty when nothing was recorded.
func read_log(max_bytes := EXPORT_BYTES) -> String:
	var text := ""
	for file_path: String in [path.get_basename() + ".old.jsonl", path]:
		if FileAccess.file_exists(file_path):
			text += FileAccess.get_file_as_string(file_path)
	var bytes := text.to_utf8_buffer()
	if bytes.size() <= max_bytes:
		return text
	var start := bytes.size() - max_bytes
	while start < bytes.size() and bytes[start - 1] != 10:
		start += 1
	return bytes.slice(start).get_string_from_utf8()


func _append_line(line: String) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if FileAccess.file_exists(path):
		var size_check := FileAccess.open(path, FileAccess.READ)
		if size_check != null and size_check.get_length() > MAX_BYTES:
			size_check.close()
			DirAccess.rename_absolute(path, path.get_basename() + ".old.jsonl")
	var file := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) \
			else FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("PlaytestAnalytics: cannot write %s" % path)
		return false
	file.seek_end()
	file.store_line(line)
	file.close()
	return true
