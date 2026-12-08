extends AnimatableBody3D
class_name AIVehicle


signal destination_reached


@export_group("Testing")
@export var loop_driving: bool = true
@export var restart_delay: float = 3.0

@export_group("Path")
@export var driving_path: Path3D

@export_group("Driving")
@export var driving_speed: float = 5.0
@export var acceleration: float = 2.0
@export var braking: float = 3.0
@export var direction_sample_distance: float = 0.5
@export var rotation_smoothing: float = 12.0

@export_group("Wheels")
@export var wheel_radius: float = 0.3
@export var max_steering_angle: float = 35.0
@export var steering_speed: float = 8.0
@export var steering_lookahead: float = 2.0
@export var steering_multiplier: float = 2.0


@onready var l_front_steering_pivot: Node3D = $VehicleMesh/LFrontSteeringPivot
@onready var r_front_steering_pivot: Node3D = $VehicleMesh/RFrontSteeringPivot

@onready var l_front_wheel: Node3D = $VehicleMesh/LFrontSteeringPivot/LFrontWheel
@onready var r_front_wheel: Node3D = $VehicleMesh/RFrontSteeringPivot/RFrontWheel
@onready var l_rear_wheel: Node3D = $VehicleMesh/LRearWheel
@onready var r_rear_wheel: Node3D = $VehicleMesh/RRearWheel


var current_speed: float = 0.0
var current_steering: float = 0.0
var path_progress: float = 0.0
var path_length: float = 0.0
var is_driving: bool = false


# Initialization

func _ready() -> void:
	if not multiplayer.is_server():
		return

	if driving_path != null:
		start_driving(driving_path)


# Driving

func start_driving(new_path: Path3D) -> void:
	if new_path == null or new_path.curve == null:
		return

	if new_path.curve.point_count < 2:
		return

	driving_path = new_path
	path_progress = 0.0
	path_length = driving_path.curve.get_baked_length()
	current_speed = 0.0
	current_steering = 0.0
	is_driving = path_length > 0.01

	if not is_driving:
		return

	_apply_path_transform()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if is_driving:
		_update_driving(delta)
	else:
		_update_steering(0.0, delta)


func _update_driving(delta: float) -> void:
	var remaining_distance: float = path_length - path_progress

	# Calculate the speed required to stop at the end.
	var stopping_speed: float = sqrt(
		2.0 * braking * remaining_distance
	)

	var target_speed: float = minf(
		driving_speed,
		stopping_speed
	)

	var speed_change: float = acceleration

	if target_speed < current_speed:
		speed_change = braking

	current_speed = move_toward(
		current_speed,
		target_speed,
		speed_change * delta
	)

	var previous_progress: float = path_progress

	path_progress = minf(
		path_progress + current_speed * delta,
		path_length
	)

	var distance_travelled: float = path_progress - previous_progress

	_apply_path_transform(delta)
	_update_wheel_rotation(distance_travelled)
	_update_path_steering(delta)

	if path_progress >= path_length:
		_stop_driving()


func _stop_driving() -> void:
	current_speed = 0.0
	is_driving = false

	destination_reached.emit()

	if loop_driving:
		await get_tree().create_timer(restart_delay).timeout

		if loop_driving and not is_driving:
			start_driving(driving_path)


# Path sampling

func _get_path_position(distance: float) -> Vector3:
	var sample_distance: float = clampf(
		distance,
		0.0,
		path_length
	)

	var local_position: Vector3 = driving_path.curve.sample_baked(
		sample_distance,
		true
	)

	return driving_path.to_global(local_position)


func _get_path_direction(distance: float) -> Vector3:
	var previous_position: Vector3 = _get_path_position(
		distance - direction_sample_distance
	)

	var next_position: Vector3 = _get_path_position(
		distance + direction_sample_distance
	)

	var direction: Vector3 = next_position - previous_position

	return direction.normalized()


func _apply_path_transform(delta: float = 0.0) -> void:
	var new_position: Vector3 = _get_path_position(path_progress)
	var direction: Vector3 = _get_path_direction(path_progress)

	if direction.length_squared() < 0.000001:
		global_position = new_position
		return

	var target_basis: Basis = Basis.looking_at(
		direction,
		Vector3.UP,
		true
	)

	var new_basis: Basis = target_basis

	if delta > 0.0:
		var weight: float = 1.0 - exp(-rotation_smoothing * delta)

		new_basis = global_transform.basis.slerp(
			target_basis,
			weight
		).orthonormalized()

	global_transform = Transform3D(
		new_basis,
		new_position
	)


# Wheel animation

func _update_wheel_rotation(distance: float) -> void:
	if wheel_radius <= 0.0:
		return

	var wheel_rotation: float = distance / wheel_radius

	l_front_wheel.rotate_x(wheel_rotation)
	r_front_wheel.rotate_x(wheel_rotation)
	l_rear_wheel.rotate_x(wheel_rotation)
	r_rear_wheel.rotate_x(wheel_rotation)


func _update_path_steering(delta: float) -> void:
	var current_direction: Vector3 = _get_path_direction(
		path_progress
	)

	var future_direction: Vector3 = _get_path_direction(
		path_progress + steering_lookahead
	)

	var turn_angle: float = current_direction.signed_angle_to(
		future_direction,
		Vector3.UP
	)

	var target_steering: float = clampf(
		rad_to_deg(turn_angle) * steering_multiplier,
		-max_steering_angle,
		max_steering_angle
	)

	_update_steering(target_steering, delta)


func _update_steering(target_angle: float, delta: float) -> void:
	var weight: float = 1.0 - exp(-steering_speed * delta)

	current_steering = lerpf(
		current_steering,
		target_angle,
		weight
	)

	l_front_steering_pivot.rotation.y = deg_to_rad(current_steering)
	r_front_steering_pivot.rotation.y = deg_to_rad(current_steering)
