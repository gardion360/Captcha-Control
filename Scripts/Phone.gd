# Attach to the Phone StaticBody3D (needs a CollisionShape3D child). Works like computer.gd.
extends Interactable

@export var phone_ui: PhoneUI
@export var player_camera: Camera3D

func _ready() -> void:
	interacted.connect(_on_interacted)
	phone_ui.closed.connect(close_phone)

func _on_interacted(action: String) -> void:
	if action == "primary":
		open_phone()

func open_phone() -> void:
	phone_ui.open()
	player_camera.look_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close_phone() -> void:
	phone_ui.close()
	player_camera.look_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
