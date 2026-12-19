extends Node3D

@onready var surface: MeshInstance3D = $StaticBody3D/MeshInstance3D
@onready var barrier: StaticBody3D = $StaticBody3D

var _player: CharacterBody3D
var _strength: float = 0.0
var _age: float = 1.0
var _armed: bool = true


func _ready() -> void:
	surface.hide()
	$Area3D.body_entered.connect(_on_body_entered)
	$Area3D.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D and body.is_in_group("player") and body.is_multiplayer_authority():
		_player = body


func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player = null
		_armed = true


func _physics_process(delta: float) -> void:
	var target: float = 0.0
	_age = minf(_age + delta, 1.0)
	if is_instance_valid(_player):
		var pos: Vector3 = surface.to_local(_player.global_position + Vector3.UP * 1.45)
		var focus := Vector2(pos.x, pos.y)
		var distance: float = absf(pos.z)
		target = 1.0 - smoothstep(0.45, 2.0, distance)
		surface.set_instance_shader_parameter("focus_point", focus)

		if distance > 0.85:
			_armed = true
		if _armed:
			for index: int in _player.get_slide_collision_count():
				if _player.get_slide_collision(index).get_collider() == barrier:
					_armed = false
					_age = 0.0
					surface.set_instance_shader_parameter("impact_point", focus)
					break

	_strength = move_toward(_strength, target, delta * 6.0)
	surface.visible = _strength > 0.0 or _age < 1.0
	if surface.visible:
		surface.set_instance_shader_parameter("proximity", _strength)
		surface.set_instance_shader_parameter("impact_age", _age)


func deactivate() -> void:
	set_physics_process(false)
	surface.hide()
	barrier.collision_layer = 0
	$Area3D.set_deferred("monitoring", false)
