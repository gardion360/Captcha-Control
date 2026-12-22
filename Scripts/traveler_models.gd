# Finds the 3D visitor models you add and creates them.
#   res://travelers/humans/   -> human models
#   res://travelers/androids/ -> android models (used for androids AND fake androids)
# A model is any .glb / .gltf / .tscn whose root is a Node3D that faces +Z (Godot's glTF default).
# Optional: a node named "Head" marks where the passport camera looks; an AnimationPlayer with
# "walk" and "idle" animations is played automatically. With no models, placeholders are used.
class_name TravelerModels
extends RefCounted

const ROOT := "res://travelers"
const FOLDERS := {"human": "humans", "android": "androids"}
const SCENE_EXTENSIONS := ["glb", "gltf", "tscn", "scn"]

static var _lists := {}

static func list(pool: String) -> Array[String]:
	if _lists.has(pool):
		return _lists[pool]
	var found: Array[String] = []
	var dir := ROOT.path_join(FOLDERS.get(pool, pool))
	if DirAccess.dir_exists_absolute(dir):
		for file: String in DirAccess.get_files_at(dir):
			# exported games list "x.glb.import" / "x.tscn.remap" instead of the original name
			var base := file.trim_suffix(".remap").trim_suffix(".import")
			if base.get_extension().to_lower() in SCENE_EXTENSIONS:
				var path := dir.path_join(base)
				if not found.has(path):
					found.append(path)
	found.sort()
	_lists[pool] = found
	return found

# entry = { "pool": "human"|"android", "path": "" (placeholder) or a scene path, "seed": int }
static func pick(pool: String, rng: RandomNumberGenerator) -> Dictionary:
	var paths := list(pool)
	var entry := {"pool": pool, "path": "", "seed": rng.randi()}
	if not paths.is_empty():
		entry["path"] = paths[rng.randi() % paths.size()]
	return entry

# a different-looking visitor of the same kind (for "photo does not match" documents)
static func pick_other(entry: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	if entry.has("parts"):
		return NpcRandomizer.other_look(entry, rng)    # built from sheet parts: roll a different look
	var paths := list(entry["pool"])
	var out := entry.duplicate()
	out["seed"] = rng.randi()
	if paths.size() >= 2:
		var choice: String = entry["path"]
		while choice == entry["path"]:
			choice = paths[rng.randi() % paths.size()]
		out["path"] = choice
	else:
		out["path"] = ""    # only one real model: use a placeholder face so the photo really differs
	return out

static func instantiate(entry: Dictionary) -> Node3D:
	if entry.has("parts"):
		return PartLibrary.build(entry)
	var path: String = entry.get("path", "")
	if path != "" and ResourceLoader.exists(path):
		var res := load(path)
		if res is PackedScene:
			var node := (res as PackedScene).instantiate()
			if node is Node3D:
				return node
			node.free()
	return PlaceholderModel.build(entry)
