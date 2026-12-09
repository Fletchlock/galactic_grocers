extends AnimatableBody3D
class_name AIVehicle


signal destination_reached


enum State {
	IDLE,
	ARRIVING,
	PARKING,
	PARKED
}


@export_group("Road Paths")
@export var left_to_right: Path3D
@export var right_to_left: Path3D

@export_group("Driving")
@export var driving_speed: float = 5.0
@export var parking_speed: float = 2.0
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

@export_group("Testing")
@export var loop_driving: bool = true
@export var restart_delay: float = 3.0


@onready var l_front_steering_pivot: Node3D = $VehicleMesh/LFrontSteeringPivot
@onready var r_front_steering_pivot: Node3D = $VehicleMesh/RFrontSteeringPivot

@onready var l_front_wheel: Node3D = $VehicleMesh/LFrontSteeringPivot/LFrontWheel
@onready var r_front_wheel: Node3D = $VehicleMesh/RFrontSteeringPivot/RFrontWheel
@onready var l_rear_wheel: Node3D = $VehicleMesh/LRearWheel
@onready var r_rear_wheel: Node3D = $VehicleMesh/RRearWheel


# Vehicle state

var current_state: State = State.IDLE

var current_speed: float = 0.0
var current_steering: float = 0.0

var assigned_parking_spot: ParkingSpot = null
var arriving_from_left: bool = true


# Route

var road_path: Path3D = null
var parking_path: Path3D = null

var road_end_offset: float = 0.0
var route_length: float = 0.0
var route_progress: float = 0.0


# Initialization

func _ready() -> void:
	if not multiplayer.is_server():
		return

	_start_random_route.call_deferred()


func _exit_tree() -> void:
	_release_parking_spot()


# Parking spot selection

func _get_available_parking_spots() -> Array[ParkingSpot]:
	var available_spots: Array[ParkingSpot] = []

	for node: Node in get_tree().get_nodes_in_group("parking_spots"):
		var spot: ParkingSpot = node as ParkingSpot

		if spot != null and spot.is_available():
			available_spots.append(spot)

	return available_spots


func _release_parking_spot() -> void:
	if is_instance_valid(assigned_parking_spot):
		if assigned_parking_spot.assigned_vehicle == self:
			assigned_parking_spot.release()

	assigned_parking_spot = null


# Route initialization

func _start_random_route() -> void:
	var available_spots: Array[ParkingSpot] = _get_available_parking_spots()

	if available_spots.is_empty():
		print("AIVehicle: No available parking spots.")
		return

	if not _is_valid_path(left_to_right):
		push_warning("AIVehicle: Invalid LeftToRight road path.")
		return

	if not _is_valid_path(right_to_left):
		push_warning("AIVehicle: Invalid RightToLeft road path.")
		return

	var spot: ParkingSpot = available_spots.pick_random()

	arriving_from_left = randf() < 0.5

	if arriving_from_left:
		road_path = left_to_right
	else:
		road_path = right_to_left

	parking_path = spot.get_arrival_path(arriving_from_left)

	if not _is_valid_path(parking_path):
		push_warning("AIVehicle: Invalid parking path.")
		return

	# Find where the parking curve joins the road.
	var parking_entry: Vector3 = parking_path.to_global(
		parking_path.curve.get_point_position(0)
	)

	road_end_offset = road_path.curve.get_closest_offset(
		road_path.to_local(parking_entry)
	)

	# Verify that both paths connect.
	var road_entry: Vector3 = road_path.to_global(
		road_path.curve.sample_baked(road_end_offset, true)
	)

	var connection_distance: float = road_entry.distance_to(
		parking_entry
	)

	if connection_distance > 0.1:
		push_warning(
			"AIVehicle: Parking path does not align with road path. Gap: "
			+ str(connection_distance)
		)
		return

	if not spot.reserve(self):
		return

	assigned_parking_spot = spot

	route_length = road_end_offset
	route_length += parking_path.curve.get_baked_length()

	route_progress = 0.0
	current_speed = 0.0
	current_steering = 0.0

	l_front_steering_pivot.rotation.y = 0.0
	r_front_steering_pivot.rotation.y = 0.0

	current_state = State.ARRIVING

	_apply_route_transform()
	reset_physics_interpolation()

	print(
		"AIVehicle: Reserved ", spot.name,
		" | Arriving from ",
		"LEFT" if arriving_from_left else "RIGHT"
	)


func _is_valid_path(path: Path3D) -> bool:
	if path == null or path.curve == null:
		return false

	return (
		path.curve.point_count >= 2
		and path.curve.get_baked_length() > 0.01
	)


# Physics

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	match current_state:
		State.ARRIVING, State.PARKING:
			_update_driving(delta)

		State.PARKED:
			_update_steering(0.0, delta)
			_apply_route_transform(delta)


# Driving

func _update_driving(delta: float) -> void:
	var remaining_distance: float = maxf(
		route_length - route_progress,
		0.0
	)

	var target_speed: float = driving_speed

	var safe_braking: float = maxf(braking, 0.01)

	if current_state == State.ARRIVING:
		var distance_to_parking: float = maxf(
			road_end_offset - route_progress,
			0.0
		)

		# Slow down before entering the parking curve.
		var approach_speed: float = sqrt(
			parking_speed * parking_speed
			+ 2.0 * safe_braking * distance_to_parking
		)

		target_speed = minf(driving_speed, approach_speed)

	else:
		target_speed = parking_speed

	# Brake towards the final parking position.
	var stopping_speed: float = sqrt(
		2.0 * safe_braking * remaining_distance
	)

	target_speed = minf(target_speed, stopping_speed)

	var speed_change: float = acceleration

	if target_speed < current_speed:
		speed_change = braking

	current_speed = move_toward(
		current_speed,
		target_speed,
		speed_change * delta
	)

	var previous_progress: float = route_progress

	route_progress = minf(
		route_progress + current_speed * delta,
		route_length
	)

	# Prevent creeping at the very end of the route.
	if route_length - route_progress < 0.005:
		route_progress = route_length

	var distance_travelled: float = (
		route_progress - previous_progress
	)

	if current_state == State.ARRIVING:
		if route_progress >= road_end_offset:
			current_state = State.PARKING

			print("AIVehicle: Parking.")

	_apply_route_transform(delta)
	_update_wheel_rotation(distance_travelled)
	_update_path_steering(delta)

	if route_progress >= route_length:
		_finish_parking()


func _finish_parking() -> void:
	current_speed = 0.0
	current_state = State.PARKED

	if is_instance_valid(assigned_parking_spot):
		assigned_parking_spot.occupy()

		print(
			"AIVehicle: Parked at ",
			assigned_parking_spot.name
		)

	destination_reached.emit()

	if loop_driving:
		await get_tree().create_timer(restart_delay).timeout

		if loop_driving and current_state == State.PARKED:
			_release_parking_spot()
			current_state = State.IDLE
			_start_random_route()


# Route sampling

func _get_route_position(distance: float) -> Vector3:
	var sample_distance: float = clampf(
		distance,
		0.0,
		route_length
	)

	# Shared road curve.
	if sample_distance <= road_end_offset:
		return road_path.to_global(
			road_path.curve.sample_baked(
				sample_distance,
				true
			)
		)

	# Individual parking curve.
	var parking_distance: float = (
		sample_distance - road_end_offset
	)

	return parking_path.to_global(
		parking_path.curve.sample_baked(
			parking_distance,
			true
		)
	)


func _get_route_direction(distance: float) -> Vector3:
	var previous_position: Vector3 = _get_route_position(
		distance - direction_sample_distance
	)

	var next_position: Vector3 = _get_route_position(
		distance + direction_sample_distance
	)

	var direction: Vector3 = next_position - previous_position

	return direction.normalized()


func _apply_route_transform(delta: float = 0.0) -> void:
	var new_position: Vector3 = _get_route_position(
		route_progress
	)

	var direction: Vector3 = _get_route_direction(
		route_progress
	)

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
		var weight: float = 1.0 - exp(
			-rotation_smoothing * delta
		)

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
	var current_direction: Vector3 = _get_route_direction(
		route_progress
	)

	var future_direction: Vector3 = _get_route_direction(
		route_progress + steering_lookahead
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
	var weight: float = 1.0 - exp(
		-steering_speed * delta
	)

	current_steering = lerpf(
		current_steering,
		target_angle,
		weight
	)

	l_front_steering_pivot.rotation.y = deg_to_rad(
		current_steering
	)

	r_front_steering_pivot.rotation.y = deg_to_rad(
		current_steering
	)
