extends Node

## Central audio database for music and sound effects.
## Loads entries from res://audio_database.json and provides lookup & SFX playback.

const DB_PATH := "res://audio_database.json"

var entries: Dictionary = {} # id -> Dictionary
var _sfx_player: AudioStreamPlayer

func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	add_child(_sfx_player)
	reload_database()

func reload_database() -> void:
	entries.clear()
	if not FileAccess.file_exists(DB_PATH):
		push_warning("AudioDB: database file not found at %s" % DB_PATH)
		return
	var text := FileAccess.get_file_as_string(DB_PATH)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("AudioDB: invalid JSON in %s" % DB_PATH)
		return
	for category in ["music", "sfx"]:
		var list: Array = parsed.get(category, [])
		for item in list:
			if item is Dictionary and item.has("id"):
				var entry: Dictionary = item.duplicate()
				entry["category"] = category
				entries[entry["id"]] = entry

func get_entry(id: String) -> Dictionary:
	return entries.get(id, {})

func list_by_category(category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in entries.values():
		if entry.get("category", "") == category:
			result.append(entry)
	return result

func play_sfx(id: String) -> void:
	var entry := get_entry(id)
	if entry.is_empty():
		push_warning("AudioDB: unknown audio id '%s'" % id)
		return
	var path: String = entry.get("path", "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = float(entry.get("volume_db", 0.0))
	_sfx_player.bus = StringName(entry.get("bus", "Master"))
	_sfx_player.play()
