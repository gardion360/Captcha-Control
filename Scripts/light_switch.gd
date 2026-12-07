extends Interactable

## Toggles assigned Light3D nodes when the player interacts with this switch.

@export var lights: Array[Light3D] = []
@export var start_on := true
@export var switch_mesh: Node3D

var is_on := true

func _ready() -> void:
	is_on = start_on
	_apply_state()
	interacted.connect(_on_interacted)

func _on_interacted(action: String) -> void:
	if action == "primary":
		toggle()

func toggle() -> void:
	is_on = not is_on
	_apply_state()
	if has_node("/root/AudioDB"):
		get_node("/root/AudioDB").play_sfx("light_switch")

func _apply_state() -> void:
	for light in lights:
		if light:
			light.visible = is_on
	if switch_mesh:
		switch_mesh.rotation_degrees.x = -15.0 if is_on else 15.0
