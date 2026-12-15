# Put one of these (a Node3D) where visitors should stand at the booth. It shows the current visitor's
# 3D model, walks them in, and walks them out after your decision.
# Models face +Z, so rotate this node until +Z points at the player's camera.
class_name TravelerStage
extends Node3D

@export var enter_offset := Vector3(-3.0, 0.0, 0.0)           # where visitors come from (local space)
@export var approve_exit_offset := Vector3(3.0, 0.0, 0.0)     # approved visitors walk this way
@export var deny_exit_offset := Vector3(-3.0, 0.0, 0.0)       # denied visitors go back
@export var walk_time := 1.5

var _model: Node3D
var _tween: Tween

func _ready() -> void:
	Game.traveler_changed.connect(_on_traveler)
	Game.decision_made.connect(_on_decision)
	if Game.current:
		_on_traveler(Game.current)

func _on_traveler(t: Traveler) -> void:
	_clear()
	if t == null:
		return
	_model = TravelerModels.instantiate(t.model)
	add_child(_model)
	_model.position = enter_offset
	_face(-enter_offset)
	_play("walk")
	_tween = create_tween()
	_tween.tween_property(_model, "position", Vector3.ZERO, walk_time)
	_tween.tween_property(_model, "rotation:y", 0.0, 0.3)
	_tween.tween_callback(_play.bind("idle"))

func _on_decision(approved: bool) -> void:
	if _model == null:
		return
	var target := approve_exit_offset if approved else deny_exit_offset
	if _tween:
		_tween.kill()
	_face(target - _model.position)
	_play("walk")
	_tween = create_tween()
	_tween.tween_property(_model, "position", target, walk_time)

func _clear() -> void:
	if _tween:
		_tween.kill()
	if _model:
		_model.queue_free()
		_model = null

func _face(direction: Vector3) -> void:
	if direction.length() > 0.01:
		_model.rotation.y = atan2(direction.x, direction.z)

func _play(animation: String) -> void:
	if _model == null:
		return
	for node in _model.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		if player.has_animation(animation):
			player.play(animation)
			return
