extends Node

## Manages per-username save files under user://saves/<username>.json.

const SAVES_DIR := "user://saves/"
const PROFILE_PATH := "user://profile.json"

var username: String = "Player"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVES_DIR)
	_load_last_username()

func set_username(new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed.is_empty():
		return
	username = trimmed
	_save_last_username()

func get_username() -> String:
	return username

func get_save_path(user: String = username) -> String:
	var safe := _sanitize_filename(user)
	return SAVES_DIR + safe + ".json"

func save_game(data: Dictionary) -> Error:
	var payload := {
		"username": username,
		"saved_at": Time.get_datetime_string_from_system(),
		"data": data,
	}
	var file := FileAccess.open(get_save_path(), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, "\t"))
	return OK

func load_game(user: String = username) -> Dictionary:
	var path := get_save_path(user)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed.get("data", {})
	return {}

func delete_save(user: String = username) -> Error:
	var path := get_save_path(user)
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	return DirAccess.remove_absolute(path)

func list_saves() -> Array[String]:
	var names: Array[String] = []
	var dir := DirAccess.open(SAVES_DIR)
	if dir == null:
		return names
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			names.append(fname.get_basename())
		fname = dir.get_next()
	dir.list_dir_end()
	return names

func _sanitize_filename(raw: String) -> String:
	var regex := RegEx.new()
	regex.compile("[^A-Za-z0-9_\\-]")
	var cleaned := regex.sub(raw, "_", true)
	return cleaned if not cleaned.is_empty() else "Player"

func _save_last_username() -> void:
	var file := FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"username": username}))

func _load_last_username() -> void:
	if not FileAccess.file_exists(PROFILE_PATH):
		return
	var file := FileAccess.open(PROFILE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary and parsed.has("username"):
		var saved_name := str(parsed["username"]).strip_edges()
		if not saved_name.is_empty():
			username = saved_name
