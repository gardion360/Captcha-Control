# Assembles a visitor out of Blender parts: hair, arms, torso, legs, top, jacket, bottoms, shoes, face.
#
# Where the parts live (res://travelers/parts/), either way works and both can be mixed:
#   1. One file per part, named exactly like the sheet:   HM5.glb, AMR12.glb, ... (.gltf/.tscn/.scn too)
#   2. Nodes inside bigger files: any .glb in that folder that contains a node named HM5, AMR12 ...
#
# Every part is exported from Blender in the SAME place, so they line up when stacked: feet on the floor
# at the origin, facing +Z, all parts sharing one origin. (Rigged characters sharing one skeleton are
# not handled here; see the notes at the bottom.)
# A part that cannot be found is skipped with a warning; if none are found, a placeholder is used.
class_name PartLibrary
extends RefCounted

const FOLDER := "res://travelers/parts"
const EXTENSIONS := ["glb", "gltf", "tscn", "scn"]

static var _files := {}        # lower-case part name -> scene path
static var _nodes := {}        # lower-case node name -> scene path (a part inside a bigger file)
static var _indexed := false
static var _warned := {}

static func reload() -> void:
    _indexed = false
    _files.clear()
    _nodes.clear()
    _warned.clear()

static func _index() -> void:
    if _indexed:
        return
    _indexed = true
    if not DirAccess.dir_exists_absolute(FOLDER):
        return
    for file: String in DirAccess.get_files_at(FOLDER):
        var base := file.trim_suffix(".remap").trim_suffix(".import")
        if base.get_extension().to_lower() in EXTENSIONS:
            _files[base.get_basename().to_lower()] = FOLDER.path_join(base)

# part names that exist only as nodes inside a bigger scene are found lazily (see _find_in_scenes)
static func has_part(part_name: String) -> bool:
    _index()
    return _files.has(part_name.to_lower()) or _find_in_scenes(part_name) != ""

static func build(entry: Dictionary) -> Node3D:
    _index()
    var root := Node3D.new()
    root.name = "NPC"
    var parts: Dictionary = entry.get("parts", {})
    var added := 0
    for slot in NpcDatabase.SLOTS:
        var part_name: String = parts.get(slot, "")
        if part_name == "":
            continue
        var node := _make_part(part_name)
        if node == null:
            _warn_once(part_name)
            continue
        node.name = part_name
        root.add_child(node)
        added += 1
    if added == 0:
        root.free()
        return PlaceholderModel.build(entry)
    _add_head_marker(root, parts.get("face", ""))
    return root

static func _make_part(part_name: String) -> Node3D:
    var key := part_name.to_lower()
    if _files.has(key):
        var res := load(_files[key])
        if res is PackedScene:
            var node := (res as PackedScene).instantiate()
            if node is Node3D:
                return node
            node.free()
        return null
    var scene_path := _find_in_scenes(part_name)
    if scene_path == "":
        return null
    var scene := (load(scene_path) as PackedScene).instantiate()
    var found := scene.find_child(part_name, true, false)
    if found == null:
        for n in scene.find_children("*", "Node3D", true, false):
            if n.name.to_lower() == key:
                found = n
                break
    if not (found is Node3D):
        scene.free()
        return null
    var part := found as Node3D
    var keep: Transform3D = part.transform
    if scene is Node3D and part.get_parent() != null:
        keep = _relative_transform(part, scene)
    part.get_parent().remove_child(part)
    part.transform = keep
    scene.free()
    return part

# the part's transform relative to the scene root (the scene is not in the tree, so add up the parents)
static func _relative_transform(node: Node3D, scene_root: Node) -> Transform3D:
    var t := Transform3D.IDENTITY
    var n: Node = node
    while n != null and n != scene_root:
        if n is Node3D:
            t = (n as Node3D).transform * t
        n = n.get_parent()
    return t

# looks inside the scenes of the parts folder for a node with this name (each file is opened once)
static func _find_in_scenes(part_name: String) -> String:
    var key := part_name.to_lower()
    if _nodes.has(key):
        return _nodes[key]
    if _nodes.has("__scanned__"):
        return ""
    _nodes["__scanned__"] = true
    for file_key in _files:
        var res := load(_files[file_key])
        if not (res is PackedScene):
            continue
        var scene := (res as PackedScene).instantiate()
        for n in scene.find_children("*", "Node3D", true, false):
            var node_key := String(n.name).to_lower()
            if not _files.has(node_key) and not _nodes.has(node_key):
                _nodes[node_key] = _files[file_key]
        scene.free()
    return _nodes.get(key, "")

# the passport camera looks for a node named "Head"; put one at the face if the parts have none
static func _add_head_marker(root: Node3D, face_name: String) -> void:
    if root.find_child("Head", true, false) != null:
        return
    var marker := Node3D.new()
    marker.name = "Head"
    var position := Vector3(0, 1.6, 0)
    var face := root.get_node_or_null(face_name) if face_name != "" else null
    if face is Node3D:
        var box := AABB()
        var first := true
        for m in (face as Node3D).find_children("*", "MeshInstance3D", true, false) + ([face] if face is MeshInstance3D else []):
            var mi := m as MeshInstance3D
            var b := mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
            box = b if first else box.merge(b)
            first = false
        if not first:
            position = box.get_center()
    root.add_child(marker)
    marker.position = position

static func _warn_once(part_name: String) -> void:
    if _warned.has(part_name):
        return
    _warned[part_name] = true
    push_warning("PartLibrary: part '%s' not found in %s (skipped)" % [part_name, FOLDER])

# NOTES
# - Skinned characters: if every part is skinned to the same skeleton, put the whole rig in one scene
#   and swap meshes instead. Ask me and I'll add a skeleton-based assembler.
# - Animations: add walk/idle to a part named like the torso or to a separate AnimationPlayer scene.
