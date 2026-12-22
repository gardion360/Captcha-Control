# Everything that belongs to ONE save: progress, the ID numbers and NPC looks already used,
# story flags and which events have happened. Stored as JSON in user://saves/<slot>.json
# (on Windows: %APPDATA%\Godot\app_userdata\<project>\saves\).
class_name SaveData
extends RefCounted

const FOLDER := "user://saves"
const VERSION := 1

var slot := "slot1"
var day := 1                 # the next day to play
var score := 0
var mistakes := 0
var processed := 0
var used_ids := {}           # ID numbers already handed out in this save
var used_looks := {}         # pool name -> { look key: true }
var flags := {}              # story flags set by events
var events_done := {}        # event id -> { "day": int, "approved": bool }
var recent_looks := {}       # pool name -> last few looks (not saved; used for variety)

static func clean_slot(name: String) -> String:
	var out := ""
	for ch in name:
		if ch.is_valid_identifier() or ch == "-" or ch.is_valid_int():
			out += ch
	return out if out != "" else "slot1"

static func path_for(slot_name: String) -> String:
	return FOLDER.path_join(clean_slot(slot_name) + ".json")

static func exists(slot_name: String) -> bool:
	return FileAccess.file_exists(path_for(slot_name))

static func list_slots() -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute(FOLDER):
		for f: String in DirAccess.get_files_at(FOLDER):
			if f.get_extension() == "json":
				out.append(f.get_basename())
	out.sort()
	return out

static func new_slot(slot_name: String) -> SaveData:
	var s := SaveData.new()
	s.slot = clean_slot(slot_name)
	return s

# returns null when the slot does not exist or is damaged (a damaged file is kept as <slot>.json.bad)
static func load_slot(slot_name: String) -> SaveData:
	var path := path_for(slot_name)
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if not (data is Dictionary):
		push_warning("SaveData: %s is damaged, keeping it as .bad" % path)
		DirAccess.rename_absolute(path, path + ".bad")
		return null
	var s := SaveData.new()
	s.slot = clean_slot(slot_name)
	s.day = int(data.get("day", 1))
	s.score = int(data.get("score", 0))
	s.mistakes = int(data.get("mistakes", 0))
	s.processed = int(data.get("processed", 0))
	for id in data.get("used_ids", []):
		s.used_ids[str(id)] = true
	var looks: Dictionary = data.get("used_looks", {})
	for pool_name in looks:
		var set := {}
		for key in looks[pool_name]:
			set[str(key)] = true
		s.used_looks[str(pool_name)] = set
	for f in data.get("flags", []):
		s.flags[str(f)] = true
	var done: Dictionary = data.get("events_done", {})
	for id in done:
		s.events_done[str(id)] = done[id]
	return s

# writes to a temporary file first, so a crash never leaves a half-written save
func save() -> bool:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var looks := {}
	for pool_name in used_looks:
		looks[pool_name] = (used_looks[pool_name] as Dictionary).keys()
	var data := {
		"version": VERSION, "day": day, "score": score, "mistakes": mistakes, "processed": processed,
		"used_ids": used_ids.keys(), "used_looks": looks, "flags": flags.keys(), "events_done": events_done,
	}
	var path := path_for(slot)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("SaveData: cannot write %s" % tmp)
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	if DirAccess.rename_absolute(tmp, path) != OK:
		# Windows refuses to rename over an existing file in some cases
		DirAccess.remove_absolute(path)
		return DirAccess.rename_absolute(tmp, path) == OK
	return true

func delete() -> void:
	DirAccess.remove_absolute(path_for(slot))

# ---------------------------------------------------------------- looks

func look_used(pool_name: String, key: String) -> bool:
	return (used_looks.get(pool_name, {}) as Dictionary).has(key)

func look_count(pool_name: String) -> int:
	return (used_looks.get(pool_name, {}) as Dictionary).size()

func mark_look(pool_name: String, key: String) -> void:
	if not used_looks.has(pool_name):
		used_looks[pool_name] = {}
	used_looks[pool_name][key] = true

# ---------------------------------------------------------------- flags

func has_flag(name: String) -> bool:
	return flags.has(name)

func set_flag(name: String) -> void:
	flags[name] = true

func clear_flag(name: String) -> void:
	flags.erase(name)
