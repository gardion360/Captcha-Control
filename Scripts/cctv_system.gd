extends Node

## Renders a 3D CCTV camera outside the room facing the window and displays
## the live feed (with a simple REC overlay) onto a target MeshInstance3D.

@export var screen_mesh: MeshInstance3D
@export var target_window: Node3D
@export var resolution := Vector2i(512, 384)
@export var surface_index := 0
@export var flip_vertical := false
@export var camera_offset := Vector3(0.0, 1.2, 4.5)
@export var camera_fov := 55.0
@export var camera_label := "CAM 01 // OUTSIDE"
@export var custom_camera_marker: Node3D

var viewport: SubViewport
var camera: Camera3D
var _rec_dot: ColorRect
var _time_label: Label
var _blink_timer := 0.0

func _ready() -> void:
	if screen_mesh == null:
		push_warning("CCTVSystem: screen_mesh is not assigned")
		return

	viewport = SubViewport.new()
	viewport.size = resolution
	viewport.disable_3d = false
	viewport.world_3d = get_viewport().world_3d
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	camera = Camera3D.new()
	camera.fov = camera_fov
	viewport.add_child(camera)

	# Position the camera outside facing the window
	if custom_camera_marker:
		camera.global_transform = custom_camera_marker.global_transform
	elif target_window:
		var win_pos := target_window.global_position
		if target_window is VisualInstance3D:
			win_pos = target_window.global_transform * (target_window as VisualInstance3D).get_aabb().get_center()
		camera.global_position = win_pos + camera_offset
		camera.look_at(win_pos, Vector3.UP)
	else:
		camera.global_position = camera_offset
		camera.look_at(Vector3.ZERO, Vector3.UP)

	# Add a minimal CCTV HUD overlay inside the SubViewport
	var hud := Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(hud)

	var label := Label.new()
	label.text = camera_label
	label.position = Vector2(12, 10)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85, 0.95))
	hud.add_child(label)

	_rec_dot = ColorRect.new()
	_rec_dot.color = Color(1.0, 0.2, 0.2, 0.95)
	_rec_dot.size = Vector2(12, 12)
	_rec_dot.position = Vector2(resolution.x - 28, 16)
	hud.add_child(_rec_dot)

	_time_label = Label.new()
	_time_label.position = Vector2(12, resolution.y - 36)
	_time_label.add_theme_font_size_override("font_size", 22)
	_time_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85, 0.95))
	hud.add_child(_time_label)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = viewport.get_texture()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if flip_vertical:
		mat.uv1_scale = Vector3(1, -1, 1)
		mat.uv1_offset = Vector3(0, 1, 0)
	screen_mesh.set_surface_override_material(surface_index, mat)

func _process(delta: float) -> void:
	if _rec_dot:
		_blink_timer += delta
		if _blink_timer >= 0.7:
			_blink_timer = 0.0
			_rec_dot.visible = not _rec_dot.visible
	if _time_label:
		_time_label.text = Time.get_time_string_from_system()
