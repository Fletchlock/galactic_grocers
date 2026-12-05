extends Area3D
class_name LaunchPad

@export_group("Launch Settings")
@export var upward_strength: float = 20.0
@export var forward_strength: float = 6.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body.has_method("receive_launch"):
		return

	if not body.is_multiplayer_authority():
		return

	var direction: Vector3 = -global_transform.basis.z
	direction.y = 0.0
	direction = direction.normalized()

	var launch_velocity: Vector3 = (
		Vector3.UP * upward_strength
		+ direction * forward_strength
	)

	body.receive_launch(launch_velocity)
