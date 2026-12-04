extends Area3D

@export var knockback_strength: float = 10.0
@export var upward_strength: float = 2.0

var _previous_position: Vector3 = Vector3.ZERO
var _swing_direction: Vector3 = Vector3.ZERO


func _ready() -> void:
	_previous_position = global_position
	body_entered.connect(_on_body_entered)


func _physics_process(_delta: float) -> void:
	var movement: Vector3 = global_position - _previous_position
	movement.y = 0.0

	if movement.length_squared() > 0.000001:
		_swing_direction = movement.normalized()

	_previous_position = global_position


func _on_body_entered(body: Node3D) -> void:
	if not body.has_method("receive_conveyor_knockback"):
		return

	if not body.is_multiplayer_authority():
		return

	var direction: Vector3 = _swing_direction

	if direction.is_zero_approx():
		direction = body.global_position - global_position
		direction.y = 0.0
		direction = direction.normalized()

	var impulse: Vector3 = direction * knockback_strength
	impulse.y = upward_strength

	body.receive_conveyor_knockback(impulse)
