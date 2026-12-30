extends AnimatableBody3D
class_name AIVehicle


signal destination_reached
signal route_started

enum State {
	IDLE,
	ARRIVING,
	PARKING,
	PARKED,
	WAITING_TO_DEPART,
	REVERSING,
	SHIFTING,
	DEPARTING
}

# Vehicle colour palette

const CAR_COLOURS: Array[Color] = [
	Color("#004225"), # British Racing Green
	Color("#E31B23"), # Ferrari Red
	Color("#89CFF0"), # Baby Blue
	Color("#702963"), # Plum Purple
	Color("#F2F2ED"), # Classic White
	Color("#FF6500")  # Mopar Orange
]

const TRIM_COLOURS: Array[Color] = [
	Color("#002619"), # Dark green
	Color("#E8E5DC"), # Ivory white
	Color("#F2F2ED"), # Classic white
	Color("#202024"), # Charcoal black
	Color("#202024"), # Charcoal black
	Color("#202024")  # Charcoal black
]

@export_group("Multiplayer")
@export var network_smoothing: float = 15.0
@export var network_position: Vector3 = Vector3.ZERO
@export var network_rotation: Quaternion = Quaternion.IDENTITY
@export var network_speed: float = 0.0
@export var network_steering: float = 0.0
@export var network_state: int = 0
@export var network_is_braking: bool = false
@export var network_body_index: int = 0
@export var network_colour_index: int = 0:
	set(value):
		network_colour_index = value

		if is_node_ready():
			_apply_vehicle_colour()

@export_group("Vehicle Bodies")
@export var body_meshes: Array[Mesh] = []

@export var courier_order_id: int = -1

@export_group("Road Paths")
@export var left_to_right: Path3D
@export var right_to_left: Path3D

@export_group("Driving")
@export var driving_speed: float = 5.0
@export var parking_speed: float = 3.0
@export var reversing_speed: float = 2.0
@export var acceleration: float = 2.0
@export var braking: float = 1.5
@export var direction_sample_distance: float = 0.5
@export var rotation_smoothing: float = 12.0
@export var shift_delay: float = 0.5
@export var engine_start_delay: float = 2.0

@export_group("Wheels")
@export var wheel_radius: float = 0.3
@export var max_steering_angle: float = 35.0
@export var steering_speed: float = 8.0
@export var steering_lookahead: float = 2.0
@export var steering_multiplier: float = 2.0

@export_group("Reverse Steering")
@export var reverse_steering_lookahead: float = 1.0
@export var reverse_steering_multiplier: float = 1.2
@export var reverse_max_steering_angle: float = 24.0
@export var reverse_turn_in_distance: float = 1.8
@export var reverse_straighten_distance: float = 2.0

@export_group("Obstacle Detection")
@export var obstacle_detection_enabled: bool = true
@export var obstacle_stop_distance: float = 1.0

@export_group("Audio")
@export var engine_fade_duration: float = 1.0
@export var engine_crossfade_duration: float = 0.8
@export var engine_idle_pitch: float = 1.55
@export var engine_driving_pitch: float = 1.85
@export var engine_pitch_ramp_duration: float = 1.0

@export_group("Lighting")
@export var headlight_emission_energy: float = 2.0
@export var brakelight_emission_energy: float = 3.0
@export var reverselight_emission_energy: float = 2.0
@export var markerlight_emission_energy: float = 1.0

@export var headlight_emission_color: Color = Color(1.0, 0.95, 0.85)
@export var brakelight_emission_color: Color = Color(1.0, 0.02, 0.02)
@export var reverselight_emission_color: Color = Color(1.0, 1.0, 1.0)
@export var markerlight_emission_color: Color = Color(1.0, 0.4, 0.05)

@export_group("Testing")
@export var auto_depart: bool = true
@export var min_parking_duration: float = 10.0
@export var max_parking_duration: float = 30.0

# Retained for the original single-car test mode.
@export var loop_driving: bool = false
@export var restart_delay: float = 3.0


@onready var l_front_steering_pivot: Node3D = $VehicleMesh/LFrontSteeringPivot
@onready var r_front_steering_pivot: Node3D = $VehicleMesh/RFrontSteeringPivot

@onready var l_front_wheel: Node3D = $VehicleMesh/LFrontSteeringPivot/LFrontWheel
@onready var r_front_wheel: Node3D = $VehicleMesh/RFrontSteeringPivot/RFrontWheel
@onready var l_rear_wheel: Node3D = $VehicleMesh/LRearWheel
@onready var r_rear_wheel: Node3D = $VehicleMesh/RRearWheel

@onready var front_obstacle_sensor: ShapeCast3D = $FrontObstacleSensor
@onready var rear_obstacle_sensor: ShapeCast3D = $RearObstacleSensor

# Audio

@onready var engine_start: AudioStreamPlayer3D = $Audio/EngineStart
@onready var engine_loop: AudioStreamPlayer3D = $Audio/EngineLoop

@onready var body_mesh: MeshInstance3D = $VehicleMesh/Body

@onready var headlight_left: SpotLight3D = $Lights/HeadlightLeft
@onready var headlight_right: SpotLight3D = $Lights/HeadlightRight

@onready var taillight_left: OmniLight3D = $Lights/TailLightLeft
@onready var taillight_right: OmniLight3D = $Lights/TailLightRight

@onready var particle_smoke: Node3D = $ExhaustParticles/ParticleSmoke

# Vehicle visual effects

var headlight_material: BaseMaterial3D
var brakelight_material: BaseMaterial3D
var reverselight_material: BaseMaterial3D
var markerlight_material: BaseMaterial3D
var car_material: BaseMaterial3D
var trim_material: BaseMaterial3D

var is_braking: bool = false

# Engine audio

var _engine_start_volume: float = 0.0
var _engine_loop_volume: float = -5.0

var _engine_fade_tween: Tween
var _engine_crossfade_tween: Tween

var _engine_audio_initialized: bool = false
var _engine_audio_running: bool = false
var _engine_crossfade_pending: bool = false
var _engine_crossfade_timer: float = 0.0

# Vehicle state

var current_state: State = State.IDLE

var current_speed: float = 0.0
var current_steering: float = 0.0

var assigned_parking_spot: ParkingSpot = null
var arriving_from_left: bool = true

var _parking_timer: float = 0.0
var _shift_timer: float = 0.0
var _engine_start_timer: float = 0.0

var obstacle_detected: bool = false
var obstacle_distance: float = INF

var traffic_manager: VehicleTrafficManager = null

# Arrival route

var road_path: Path3D = null
var parking_path: Path3D = null

var road_end_offset: float = 0.0
var route_length: float = 0.0
var route_progress: float = 0.0


# Departure route

var departure_path: Path3D = null
var departure_road_path: Path3D = null

var departure_road_offset: float = 0.0
var reverse_path_length: float = 0.0


# Initialization

func _ready() -> void:
	_engine_start_volume = engine_start.volume_db
	_engine_loop_volume = engine_loop.volume_db

	_stop_engine_audio()

	_setup_vehicle_body()
	_setup_vehicle_materials()
	_setup_vehicle_colours()

	_update_vehicle_visuals()

	if not multiplayer.is_server():
		return

	_start_random_route.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(traffic_manager):
		traffic_manager.release_departure(self)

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


# Arrival initialization

func _start_random_route() -> void:
	var spot: ParkingSpot = assigned_parking_spot

	if not is_instance_valid(spot):
		var available_spots: Array[ParkingSpot] = (
			_get_available_parking_spots()
		)

		if available_spots.is_empty():
			print("AIVehicle: No available parking spots.")
			queue_free()
			return

		spot = available_spots.pick_random()

	if not _is_valid_path(left_to_right):
		push_warning("AIVehicle: Invalid LeftToRight road path.")
		queue_free()
		return

	if not _is_valid_path(right_to_left):
		push_warning("AIVehicle: Invalid RightToLeft road path.")
		queue_free()
		return

	arriving_from_left = randf() < 0.5

	if arriving_from_left:
		road_path = left_to_right
	else:
		road_path = right_to_left

	parking_path = spot.get_arrival_path(arriving_from_left)

	if not _is_valid_path(parking_path):
		push_warning("AIVehicle: Invalid parking path.")
		queue_free()
		return

	# Find where the parking curve joins the road.
	var parking_entry: Vector3 = parking_path.to_global(
		parking_path.curve.get_point_position(0)
	)

	road_end_offset = road_path.curve.get_closest_offset(
		road_path.to_local(parking_entry)
	)

	var road_entry: Vector3 = road_path.to_global(
		road_path.curve.sample_baked(road_end_offset, true)
	)

	var connection_distance: float = road_entry.distance_to(
		parking_entry
	)

	if connection_distance > 0.1:
		push_warning(
			"AIVehicle: Parking path does not align with road path."
			+ " Gap: " + str(connection_distance)
		)
		queue_free()
		return

	# Reserve the spot if it was not already reserved by the spawner.
	if spot.assigned_vehicle != self:
		if not spot.reserve(self):
			queue_free()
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
	_update_network_state()

	print(
		"AIVehicle: Reserved ", spot.name,
		" | Arriving from ",
		"LEFT" if arriving_from_left else "RIGHT"
	)

	route_started.emit()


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
		_update_remote_vehicle(delta)
		_update_engine_audio(delta)
		return

	var previous_speed: float = current_speed

	match current_state:
		State.ARRIVING, State.PARKING:
			_update_driving(delta)

		State.PARKED:
			_update_parked(delta)

		State.WAITING_TO_DEPART:
			_update_waiting_to_depart(delta)

		State.REVERSING:
			_update_reversing(delta)

		State.SHIFTING:
			_update_shifting(delta)

		State.DEPARTING:
			_update_departing(delta)

	# Detect vehicle deceleration.
	is_braking = current_speed < previous_speed - 0.001

	_update_vehicle_visuals()
	_update_engine_audio(delta)
	_update_network_state()


# Arrival driving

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

		var approach_speed: float = sqrt(
			parking_speed * parking_speed
			+ 2.0 * safe_braking * distance_to_parking
		)

		target_speed = minf(driving_speed, approach_speed)

	else:
		target_speed = parking_speed

	var stopping_speed: float = sqrt(
		2.0 * safe_braking * remaining_distance
	)

	target_speed = minf(target_speed, stopping_speed)

	_update_speed(target_speed, delta)

	var distance_travelled: float = _advance_progress(delta)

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

	if loop_driving:
		_parking_timer = restart_delay
	else:
		_parking_timer = randf_range(
			min_parking_duration,
			max_parking_duration
		)

	destination_reached.emit()


func _update_parked(delta: float) -> void:
	_update_steering(0.0, delta)
	_apply_route_transform(delta)

	if not auto_depart and not loop_driving:
		return

	_parking_timer -= delta

	if _parking_timer > 0.0:
		return

	if loop_driving:
		_release_parking_spot()
		current_state = State.IDLE
		_start_random_route()
	else:
		depart()


# Departure initialization

func _begin_departure() -> void:
	if not multiplayer.is_server():
		return

	if current_state != State.WAITING_TO_DEPART:
		return

	if not is_instance_valid(assigned_parking_spot):
		return

	# Use the opposite arrival curve for reversing.
	departure_path = assigned_parking_spot.get_departure_path(
		arriving_from_left
	)

	# Return in the direction we originally came from.
	if arriving_from_left:
		departure_road_path = right_to_left
	else:
		departure_road_path = left_to_right

	if not _is_valid_path(departure_path):
		push_warning("AIVehicle: Invalid departure path.")
		_parking_timer = 5.0
		return

	if not _is_valid_path(departure_road_path):
		push_warning("AIVehicle: Invalid departure road path.")
		_parking_timer = 5.0
		return

	reverse_path_length = departure_path.curve.get_baked_length()

	# Both parking curves must end at the same position.
	var reverse_start: Vector3 = departure_path.to_global(
		departure_path.curve.sample_baked(
			reverse_path_length,
			true
		)
	)

	if global_position.distance_to(reverse_start) > 0.1:
		push_warning("AIVehicle: Parking endpoints do not align.")
		_parking_timer = 5.0
		return

	# Find where the reversing curve meets the exit road.
	var departure_entry: Vector3 = departure_path.to_global(
		departure_path.curve.get_point_position(0)
	)

	departure_road_offset = departure_road_path.curve.get_closest_offset(
		departure_road_path.to_local(departure_entry)
	)

	var road_entry: Vector3 = departure_road_path.to_global(
		departure_road_path.curve.sample_baked(
			departure_road_offset,
			true
		)
	)

	if road_entry.distance_to(departure_entry) > 0.1:
		push_warning("AIVehicle: Departure path does not align with road.")
		_parking_timer = 5.0
		return

	route_progress = 0.0
	route_length = reverse_path_length

	current_speed = 0.0
	current_state = State.REVERSING

	print(
		"AIVehicle: Reversing from ",
		assigned_parking_spot.name
	)


func depart() -> void:
	if not multiplayer.is_server():
		return

	if current_state != State.PARKED:
		return

	if not is_instance_valid(assigned_parking_spot):
		return

	_engine_start_timer = engine_start_delay
	current_state = State.WAITING_TO_DEPART

	print(
		"AIVehicle: Starting engine at ",
		assigned_parking_spot.name
	)


func _update_waiting_to_depart(delta: float) -> void:
	_update_steering(0.0, delta)
	_apply_route_transform(delta)

	if not is_instance_valid(assigned_parking_spot):
		return

	# Allow the engine to idle before requesting departure.
	if _engine_start_timer > 0.0:
		_engine_start_timer -= delta
		return

	# Request traffic clearance.
	if is_instance_valid(traffic_manager):
		if not traffic_manager.request_departure(self):
			return

	# Perform the existing local traffic check.
	if not assigned_parking_spot.is_traffic_clear():
		return

	_begin_departure()

	# Release permission if departure initialization failed.
	if current_state != State.REVERSING:
		if is_instance_valid(traffic_manager):
			traffic_manager.release_departure(self)


# Reversing

func _update_reversing(delta: float) -> void:
	var remaining_distance: float = maxf(
		route_length - route_progress,
		0.0
	)

	var stopping_speed: float = sqrt(
		2.0 * maxf(braking, 0.01) * remaining_distance
	)

	var target_speed: float = minf(
		reversing_speed,
		stopping_speed
	)

	_update_speed(target_speed, delta)

	var distance_travelled: float = _advance_progress(delta)

	_apply_route_transform(delta)

	# Negative distance makes the wheels roll backwards.
	_update_wheel_rotation(-distance_travelled)
	_update_path_steering(delta)

	if route_progress >= route_length:
		_finish_reversing()


func _finish_reversing() -> void:
	current_speed = 0.0

	# The vehicle has reached the road.
	_release_parking_spot()

	current_state = State.SHIFTING
	_shift_timer = shift_delay

	print("AIVehicle: Finished reversing.")


# Gear change

func _update_shifting(delta: float) -> void:
	_update_steering(0.0, delta)
	_apply_route_transform(delta)

	_shift_timer -= delta

	if _shift_timer <= 0.0:
		_start_departing()


# Forward departure

func _start_departing() -> void:
	route_progress = 0.0

	route_length = (
		departure_road_path.curve.get_baked_length()
		- departure_road_offset
	)

	current_speed = 0.0
	current_state = State.DEPARTING

	print("AIVehicle: Departing.")


func _update_departing(delta: float) -> void:
	_update_speed(driving_speed, delta)

	var distance_travelled: float = _advance_progress(delta)

	_apply_route_transform(delta)
	_update_wheel_rotation(distance_travelled)
	_update_path_steering(delta)

	# Release traffic permission once clear of the parking area.
	if is_instance_valid(traffic_manager):
		if route_progress >= 5.0:
			traffic_manager.try_release_departure(self)

	if route_progress >= route_length:
		print("AIVehicle: Despawning.")
		queue_free()


# Shared movement helpers

func _update_speed(target_speed: float, delta: float) -> void:
	var obstacle_speed_limit: float = _get_obstacle_speed_limit()

	target_speed = minf(
		target_speed,
		obstacle_speed_limit
	)

	var speed_change: float = acceleration

	if target_speed < current_speed:
		speed_change = braking

	current_speed = move_toward(
		current_speed,
		target_speed,
		maxf(speed_change, 0.01) * delta
	)

	# Emergency movement restriction.
	if obstacle_detected:
		var available_distance: float = maxf(
			obstacle_distance - obstacle_stop_distance,
			0.0
		)

		current_speed = minf(
			current_speed,
			available_distance / maxf(delta, 0.0001)
		)


func _advance_progress(delta: float) -> float:
	if current_speed <= 0.0:
		return 0.0

	var previous_progress: float = route_progress

	route_progress = minf(
		route_progress + current_speed * delta,
		route_length
	)

	if not obstacle_detected:
		if route_length - route_progress < 0.005:
			route_progress = route_length

	return route_progress - previous_progress


# Route sampling

func _get_route_position(distance: float) -> Vector3:
	var sample_distance: float = clampf(
		distance,
		0.0,
		route_length
	)

	# Reverse along the opposite parking curve.
	if current_state == State.REVERSING or current_state == State.SHIFTING:
		var reverse_offset: float = (
			reverse_path_length - sample_distance
		)

		return departure_path.to_global(
			departure_path.curve.sample_baked(
				reverse_offset,
				true
			)
		)

	# Drive forward along the exit road.
	if current_state == State.DEPARTING:
		var road_offset: float = (
			departure_road_offset + sample_distance
		)

		return departure_road_path.to_global(
			departure_road_path.curve.sample_baked(
				road_offset,
				true
			)
		)

	# Shared arrival road curve.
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

	return (next_position - previous_position).normalized()


func _apply_route_transform(delta: float = 0.0) -> void:
	var new_position: Vector3 = _get_route_position(
		route_progress
	)

	var direction: Vector3 = _get_route_direction(
		route_progress
	)

	# The vehicle faces opposite its movement when reversing.
	if current_state == State.REVERSING or current_state == State.SHIFTING:
		direction = -direction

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
	var reversing: bool = current_state == State.REVERSING
	var lookahead: float = reverse_steering_lookahead if reversing else steering_lookahead
	var multiplier: float = reverse_steering_multiplier if reversing else steering_multiplier
	var angle_limit: float = reverse_max_steering_angle if reversing else max_steering_angle

	var current_direction: Vector3 = _get_route_direction(
		route_progress
	)

	var future_direction: Vector3 = _get_route_direction(
		route_progress + lookahead
	)

	var turn_angle: float = current_direction.signed_angle_to(
		future_direction,
		Vector3.UP
	)

	if reversing:
		turn_angle = -turn_angle

	var target_steering: float = clampf(
		rad_to_deg(turn_angle) * multiplier,
		-angle_limit,
		angle_limit
	)

	if reversing:
		var remaining_distance: float = route_length - route_progress

		# Gradually introduce steering when backing out.
		var turn_in_weight: float = smoothstep(
			0.0,
			maxf(reverse_turn_in_distance, 0.01),
			route_progress
		)

		# Gradually straighten towards the end of reversing.
		var straighten_weight: float = smoothstep(
			0.0,
			maxf(reverse_straighten_distance, 0.01),
			remaining_distance
		)

		target_steering *= turn_in_weight * straighten_weight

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


# Obstacle detection

func _get_obstacle_speed_limit() -> float:
	obstacle_detected = false
	obstacle_distance = INF

	if not obstacle_detection_enabled or current_state == State.PARKING:
		return INF

	var sensor: ShapeCast3D = front_obstacle_sensor

	if current_state == State.REVERSING:
		sensor = rear_obstacle_sensor

	sensor.force_shapecast_update()

	if not sensor.is_colliding():
		return INF

	obstacle_detected = true

	var cast_distance: float = sensor.target_position.length()

	var safe_fraction: float = (
		sensor.get_closest_collision_safe_fraction()
	)

	obstacle_distance = cast_distance * safe_fraction

	var available_distance: float = maxf(
		obstacle_distance - obstacle_stop_distance,
		0.0
	)

	var stopping_speed: float = sqrt(
		2.0 * maxf(braking, 0.01) * available_distance
	)

	return stopping_speed


# Vehicle visual effects

func _setup_vehicle_materials() -> void:
	headlight_material = _create_light_material(
		4,
		headlight_emission_color,
		headlight_emission_energy
	)

	brakelight_material = _create_light_material(
		5,
		brakelight_emission_color,
		brakelight_emission_energy
	)

	reverselight_material = _create_light_material(
		6,
		reverselight_emission_color,
		reverselight_emission_energy
	)

	markerlight_material = _create_light_material(
		7,
		markerlight_emission_color,
		markerlight_emission_energy
	)


func _setup_vehicle_body() -> void:
	if body_meshes.is_empty():
		return

	var body_index: int = clampi(
		network_body_index,
		0,
		body_meshes.size() - 1
	)

	var selected_mesh: Mesh = body_meshes[body_index]

	if selected_mesh != null:
		body_mesh.mesh = selected_mesh


func _create_light_material(
	surface_index: int,
	emission_color: Color,
	emission_energy: float
) -> BaseMaterial3D:

	if body_mesh.mesh == null:
		return null

	if surface_index >= body_mesh.mesh.get_surface_count():
		return null

	var original_material: BaseMaterial3D = (
		body_mesh.get_active_material(surface_index) as BaseMaterial3D
	)

	if original_material == null:
		push_warning("AIVehicle: Invalid light material.")
		return null

	var unique_material: BaseMaterial3D = (
		original_material.duplicate() as BaseMaterial3D
	)

	unique_material.emission = emission_color
	unique_material.emission_energy_multiplier = emission_energy
	unique_material.emission_enabled = false

	body_mesh.set_surface_override_material(
		surface_index,
		unique_material
	)

	return unique_material


func _update_vehicle_visuals() -> void:
	var engine_running: bool = current_state != State.PARKED

	var reverse_lights_on: bool = (
		current_state == State.REVERSING
	)

	var brake_lights_on: bool = engine_running and (
		is_braking
		or current_state == State.WAITING_TO_DEPART
		or current_state == State.SHIFTING
		or (obstacle_detected and current_speed <= 0.05)
	)

	# Headlights
	headlight_left.visible = engine_running
	headlight_right.visible = engine_running

	# Taillights
	taillight_left.visible = engine_running
	taillight_right.visible = engine_running

	# Material emission
	_set_material_emission(
		headlight_material,
		engine_running
	)

	_set_material_emission(
		markerlight_material,
		engine_running
	)

	_set_material_emission(
		brakelight_material,
		brake_lights_on
	)

	_set_material_emission(
		reverselight_material,
		reverse_lights_on
	)

	# Exhaust particles
	if particle_smoke.get("emitting") != engine_running:
		particle_smoke.set("emitting", engine_running)


func _set_material_emission(
	material: BaseMaterial3D,
	enabled: bool
) -> void:

	if material == null:
		return

	if material.emission_enabled != enabled:
		material.emission_enabled = enabled


# Multiplayer synchronization

func _update_network_state() -> void:
	network_position = global_position

	network_rotation = (
		global_transform.basis
		.get_rotation_quaternion()
	)

	network_speed = current_speed
	network_steering = current_steering
	network_state = int(current_state)
	network_is_braking = is_braking or (
		obstacle_detected and current_speed <= 0.05
	)


func _update_remote_vehicle(delta: float) -> void:
	var weight: float = 1.0 - exp(
		-network_smoothing * delta
	)

	# Position
	var new_position: Vector3 = global_position.lerp(
		network_position,
		weight
	)

	# Rotation
	var current_rotation: Quaternion = (
		global_transform.basis
		.get_rotation_quaternion()
	)

	var new_rotation: Quaternion = current_rotation.slerp(
		network_rotation,
		weight
	)

	global_transform = Transform3D(
		Basis(new_rotation),
		new_position
	)

	# Vehicle state
	current_state = network_state as State
	is_braking = network_is_braking

	# Smooth speed
	current_speed = lerpf(
		current_speed,
		network_speed,
		weight
	)

	# Wheel rolling
	var distance_travelled: float = current_speed * delta

	if current_state == State.REVERSING:
		distance_travelled = -distance_travelled

	if current_state == State.PARKED:
		distance_travelled = 0.0

	_update_wheel_rotation(distance_travelled)

	# Front wheel steering
	_update_steering(network_steering, delta)

	# Lights and exhaust
	_update_vehicle_visuals()


# ==================== Engine Audio ====================


func _update_engine_audio(delta: float) -> void:
	var engine_running: bool = current_state != State.PARKED

	# Initial audio state.
	if not _engine_audio_initialized:
		_engine_audio_initialized = true
		_engine_audio_running = engine_running

		if engine_running:
			if current_state == State.WAITING_TO_DEPART:
				_play_engine_start()
			else:
				_play_engine_loop()

	# Detect engine startup or shutdown.
	elif engine_running != _engine_audio_running:
		_engine_audio_running = engine_running

		if engine_running:
			_play_engine_start()
		else:
			_fade_engine_audio()

	if not engine_running:
		return

	# Wait until the startup sound approaches its end.
	if _engine_crossfade_pending:
		_engine_crossfade_timer -= delta

		if _engine_crossfade_timer <= 0.0 or not engine_start.playing:
			_engine_crossfade_pending = false
			_crossfade_engine_loop()

	_update_engine_pitch(delta)


func _play_engine_start() -> void:
	_stop_engine_audio()

	if engine_start.stream == null:
		_play_engine_loop()
		return

	engine_start.volume_db = _engine_start_volume
	engine_start.play()

	var start_duration: float = (
		engine_start.stream.get_length()
		/ maxf(engine_start.pitch_scale, 0.01)
	)

	_engine_crossfade_timer = maxf(
		0.0,
		start_duration - engine_crossfade_duration
	)

	_engine_crossfade_pending = true


func _play_engine_loop() -> void:
	_stop_engine_audio()

	engine_loop.volume_db = _engine_loop_volume
	engine_loop.pitch_scale = engine_idle_pitch
	engine_loop.play()


func _crossfade_engine_loop() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()

	engine_loop.volume_linear = 0.0
	engine_loop.play()

	var duration: float = maxf(
		engine_crossfade_duration,
		0.01
	)

	_engine_crossfade_tween = create_tween()
	_engine_crossfade_tween.set_parallel(true)

	# Bring the idle loop in early.
	_engine_crossfade_tween.tween_property(
		engine_loop,
		"volume_linear",
		db_to_linear(_engine_loop_volume),
		duration * 0.6
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Keep the starting sound audible for longer.
	_engine_crossfade_tween.tween_property(
		engine_start,
		"volume_linear",
		0.0,
		duration * 0.6
	).set_delay(
		duration * 0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	_engine_crossfade_tween.chain().tween_callback(
		_finish_engine_crossfade
	)


func _finish_engine_crossfade() -> void:
	engine_start.stop()
	engine_start.volume_db = _engine_start_volume
	engine_loop.volume_db = _engine_loop_volume


func _fade_engine_audio() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()

	_engine_crossfade_pending = false

	_engine_fade_tween = create_tween()
	_engine_fade_tween.set_parallel(true)

	var duration: float = maxf(
		engine_fade_duration,
		0.01
	)

	_engine_fade_tween.tween_property(
		engine_loop,
		"volume_db",
		-60.0,
		duration
	)

	_engine_fade_tween.tween_property(
		engine_start,
		"volume_db",
		-60.0,
		duration
	)

	_engine_fade_tween.chain().tween_callback(
		_finish_engine_fade
	)


func _finish_engine_fade() -> void:
	engine_start.stop()
	engine_loop.stop()

	engine_start.volume_db = _engine_start_volume
	engine_loop.volume_db = _engine_loop_volume
	engine_loop.pitch_scale = engine_idle_pitch


func _stop_engine_audio() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()

	_engine_crossfade_pending = false
	_engine_crossfade_timer = 0.0

	engine_start.stop()
	engine_loop.stop()

	engine_start.volume_db = _engine_start_volume
	engine_loop.volume_db = _engine_loop_volume

	engine_loop.pitch_scale = engine_idle_pitch


func _cancel_engine_fade() -> void:
	if _engine_fade_tween != null:
		if _engine_fade_tween.is_valid():
			_engine_fade_tween.kill()

	_engine_fade_tween = null


func _cancel_engine_crossfade() -> void:
	if _engine_crossfade_tween != null:
		if _engine_crossfade_tween.is_valid():
			_engine_crossfade_tween.kill()

	_engine_crossfade_tween = null


func _update_engine_pitch(delta: float) -> void:
	var speed_ratio: float = clampf(
		current_speed / maxf(driving_speed, 0.01),
		0.0,
		1.0
	)

	var target_pitch: float = lerpf(
		engine_idle_pitch,
		engine_driving_pitch,
		speed_ratio
	)

	var weight: float = 1.0 - exp(
		-3.0 * delta / maxf(engine_pitch_ramp_duration, 0.01)
	)

	engine_loop.pitch_scale = lerpf(
		engine_loop.pitch_scale,
		target_pitch,
		weight
	)


# ==================== Vehicle Colours ====================


func _setup_vehicle_colours() -> void:
	car_material = _create_colour_material(0)
	trim_material = _create_colour_material(1)

	_apply_vehicle_colour()


func _create_colour_material(
	surface_index: int
) -> BaseMaterial3D:

	var original_material: BaseMaterial3D = (
		body_mesh.get_active_material(surface_index)
		as BaseMaterial3D
	)

	if original_material == null:
		push_warning("AIVehicle: Invalid colour material.")
		return null

	var unique_material: BaseMaterial3D = (
		original_material.duplicate() as BaseMaterial3D
	)

	body_mesh.set_surface_override_material(
		surface_index,
		unique_material
	)

	return unique_material


func _apply_vehicle_colour() -> void:
	var colour_index: int = clampi(
		network_colour_index,
		0,
		CAR_COLOURS.size() - 1
	)

	if car_material != null:
		car_material.albedo_color = CAR_COLOURS[colour_index]

	if trim_material != null:
		trim_material.albedo_color = TRIM_COLOURS[colour_index]
