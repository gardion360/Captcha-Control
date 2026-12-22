# Takes photos of the 3D visitors: a passport-style head-and-shoulders shot (plain light background,
# straight on) and a wider "booth camera" shot. Created and owned by the Game autoload.
class_name PassportStudio
extends Node

const PHOTO_SIZE := Vector2i(280, 360)
const MAX_CACHED := 60

var _cache := {}
var _busy := false

# Usage:  var texture = await Game.photo(traveler.doc_model, "passport")      (or "booth")
func photo(entry: Dictionary, style: String) -> Texture2D:
    var id: String = str(entry.get("key", entry.get("path", "")))
    if id == "":
        id = "seed%d" % int(entry.get("seed", 0))
    var key := "%s|%s" % [id, style]
    if _cache.has(key):
        return _cache[key]
    while _busy:                         # one photo at a time
        await get_tree().process_frame
        if _cache.has(key):
            return _cache[key]
    _busy = true
    var tex := await _render(entry, style)
    _cache[key] = tex
    if _cache.size() > MAX_CACHED:
        _cache.erase(_cache.keys()[0])
    _busy = false
    return tex

func _render(entry: Dictionary, style: String) -> Texture2D:
    if DisplayServer.get_name() == "headless":
        return PortraitGenerator.make_texture(int(entry.get("seed", 0)))

    var viewport := SubViewport.new()
    viewport.size = PHOTO_SIZE
    viewport.own_world_3d = true
    viewport.msaa_3d = Viewport.MSAA_4X
    viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
    add_child(viewport)

    var model := TravelerModels.instantiate(entry)
    viewport.add_child(model)

    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("d9dde6") if style == "passport" else Color("1f242d")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color.WHITE
    env.ambient_light_energy = 0.55
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-15, 15, 0)    # shines toward -Z, so it lights faces looking at +Z
    viewport.add_child(light)

    var camera := Camera3D.new()
    camera.environment = env
    viewport.add_child(camera)
    _frame(camera, model, style)

    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var img := viewport.get_texture().get_image()
    viewport.queue_free()
    if img == null or img.is_empty():
        return PortraitGenerator.make_texture(int(entry.get("seed", 0)))
    return ImageTexture.create_from_image(img)

func _frame(camera: Camera3D, model: Node3D, style: String) -> void:
    var box := _bounds(model)
    var height := maxf(box.size.y, 0.5)
    var center_x := box.get_center().x
    var center_z := box.get_center().z
    var head := Vector3(center_x, box.position.y + height * 0.93, center_z)
    var marker := model.find_child("Head", true, false)
    if marker is Node3D:
        head = (marker as Node3D).global_position

    var target: Vector3
    var frame_height: float
    var angle := 0.0
    if style == "passport":
        camera.fov = 22.0
        frame_height = height * 0.30
        target = head + Vector3(0, -height * 0.03, 0)
    else:
        camera.fov = 30.0
        frame_height = height * 0.60
        target = Vector3(head.x, box.position.y + height * 0.78, head.z)
        angle = deg_to_rad(15.0)
    var distance := (frame_height * 0.5) / tan(deg_to_rad(camera.fov * 0.5))
    var position := target + Vector3(sin(angle) * distance, 0.0, cos(angle) * distance)
    camera.look_at_from_position(position, target, Vector3.UP)

static func _bounds(root: Node3D) -> AABB:
    var box := AABB()
    var first := true
    for node in root.find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := node as MeshInstance3D
        var b := mesh_instance.global_transform * mesh_instance.get_aabb()
        if first:
            box = b
            first = false
        else:
            box = box.merge(b)
    if first:
        return AABB(Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.8, 0.6))
    return box
