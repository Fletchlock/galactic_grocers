
extends Path3D
class_name TruckPath


signal truck_arrived
signal truck_departed


enum TruckState {
	IDLE,
	ARRIVING,
	PARKED,
	WAITING_TO_DEPART,
	CLOSING_DOOR,
	DEPARTING,
	STARTING_ENGINE,
	DEPARTURE_HORN
}


@export_group("Movement")
@export var arrival_speed: float = 5.0
@export var departure_speed: float = 5.0
@export var brake_light_lead_time: float = 1.0

@export_group("Networking")
@export var sync_interval: float = 0.05
@export var interpolation_speed: float = 15.0

@export_group("Testing")
@export var test_delivery: bool = false
@export var test_start_delay: float = 5.0
@export var test_park_duration: float = 10.0


@onready var path_follow: PathFollow3D = $TruckPathFollow
@onready var delivery_stop: Marker3D = $DeliveryStop
@onready var delivery_truck: Node3D = $TruckPathFollow/DeliveryTruck


var current_state: TruckState = TruckState.IDLE

var _stop_progress: float = 0.0
var _end_progress: float = 0.0

var _network_progress: float = 0.0
var _sync_timer: float = 0.0
var _sync_sequence: int = 0
var _last_received_sequence: int = -1

var _starting_for_departure: bool = false
var _audio_state_timer: float = 0.0
var _engine_crossfade_started: bool = false

var _arrival_brakes_applied: bool = false

func _ready() -> void:
	if curve == null or curve.point_count < 2:
		push_error("TruckPath: Missing curve points!")
		set_physics_process(false)
		return

	_end_progress = curve.get_baked_length()

	_stop_progress = curve.get_closest_offset(
		to_local(delivery_stop.global_position)
	)

	_reset_truck()

	if not multiplayer.is_server():
		return
	
	if not DayManager.clock_updated.is_connected(_on_clock_updated):
		DayManager.clock_updated.connect(_on_clock_updated)
	
	if test_delivery:
		await get_tree().create_timer(test_start_delay).timeout
		start_delivery()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		_process_client_movement(delta)
		return

	match current_state:
		TruckState.STARTING_ENGINE:
			_process_starting_engine(delta)

		TruckState.ARRIVING:
			_process_arrival(delta)

		TruckState.PARKED:
			_process_parked()

		TruckState.WAITING_TO_DEPART:
			_process_waiting_to_depart()

		TruckState.CLOSING_DOOR:
			_process_closing_door()

		TruckState.DEPARTURE_HORN:
			_process_departure_horn(delta)

		TruckState.DEPARTING:
			_process_departure(delta)

	_sync_timer += delta

	if _sync_timer >= sync_interval:
		_sync_timer = 0.0
		_broadcast_state(false)


# Delivery Scheduling

func _on_clock_updated(
	_day: int,
	_hour: int,
	_minute: int
) -> void:
	if not multiplayer.is_server():
		return

	if test_delivery:
		return

	if not DayManager.clock_running:
		return

	if current_state != TruckState.IDLE:
		return

	if StockOrderManager.has_due_deliveries():
		start_delivery()


# Delivery Control

func start_delivery() -> void:
	if not multiplayer.is_server():
		return

	if current_state != TruckState.IDLE:
		return

	_arrival_brakes_applied = false

	delivery_truck.set_truck_lights.rpc(true)

	_start_engine(false)


func depart() -> void:
	if not multiplayer.is_server():
		return

	if current_state != TruckState.PARKED:
		return

	delivery_truck.set_delivery_available(false)

	current_state = TruckState.WAITING_TO_DEPART

	_broadcast_state(true)

	print("DeliveryTruck: Waiting to depart")


# Movement

func _process_arrival(delta: float) -> void:
	var remaining_distance: float = absf(
		_stop_progress - path_follow.progress
	)

	var braking_distance: float = (
		arrival_speed * brake_light_lead_time
	)

	if not _arrival_brakes_applied:
		if remaining_distance <= braking_distance:
			_arrival_brakes_applied = true
			delivery_truck.set_brake_lights.rpc(true)

	path_follow.progress = move_toward(
		path_follow.progress,
		_stop_progress,
		arrival_speed * delta
	)

	if is_equal_approx(path_follow.progress, _stop_progress):
		path_follow.progress = _stop_progress
		_on_truck_arrived()


func _process_parked() -> void:
	if test_delivery:
		return

	if delivery_truck.door_animation_player.is_playing():
		return

	if delivery_truck.has_cargo_boxes():
		return

	depart()


func _process_departure(delta: float) -> void:
	path_follow.progress = move_toward(
		path_follow.progress,
		_end_progress,
		departure_speed * delta
	)

	if is_equal_approx(path_follow.progress, _end_progress):
		delivery_truck.stop_engine_audio.rpc()
		delivery_truck.set_truck_lights.rpc(false)
		
		_reset_truck()

		_broadcast_state(true)

		print("DeliveryTruck: Departed")

		truck_departed.emit()


func _process_waiting_to_depart() -> void:
	if not delivery_truck.is_cargo_clear():
		return

	delivery_truck._set_door_open(false)

	current_state = TruckState.CLOSING_DOOR

	_broadcast_state(true)

	print("DeliveryTruck: Closing door")


func _process_closing_door() -> void:
	if not delivery_truck.is_cargo_clear():
		delivery_truck._set_door_open(true)

		current_state = TruckState.WAITING_TO_DEPART

		_broadcast_state(true)

		print("DeliveryTruck: Cargo occupied, reopening door")
		return

	if not delivery_truck.is_door_closed():
		return

	_start_departure_horn()


# Client Movement

func _process_client_movement(delta: float) -> void:
	if current_state == TruckState.IDLE:
		return

	path_follow.progress = lerpf(
		path_follow.progress,
		_network_progress,
		1.0 - exp(-interpolation_speed * delta)
	)

	if absf(path_follow.progress - _network_progress) < 0.001:
		path_follow.progress = _network_progress


# Networking

func _broadcast_state(reliable: bool) -> void:
	if multiplayer.get_peers().is_empty():
		return

	_sync_sequence += 1

	if reliable:
		_sync_truck_state.rpc(
			path_follow.progress,
			current_state,
			_sync_sequence
		)
	else:
		_sync_truck_progress.rpc(
			path_follow.progress,
			current_state,
			_sync_sequence
		)


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_truck_progress(
	progress: float,
	state: int,
	sequence: int
) -> void:
	_apply_network_state(progress, state, sequence)


@rpc("authority", "call_remote", "reliable")
func _sync_truck_state(
	progress: float,
	state: int,
	sequence: int
) -> void:
	_apply_network_state(progress, state, sequence)


func _apply_network_state(
	progress: float,
	state: int,
	sequence: int
) -> void:
	if sequence <= _last_received_sequence:
		return

	_last_received_sequence = sequence

	var previous_state: TruckState = current_state

	_network_progress = progress
	current_state = state as TruckState

	if current_state == TruckState.IDLE:
		if previous_state != TruckState.IDLE:
			_reset_truck()


# State Changes

func _on_truck_arrived() -> void:
	current_state = TruckState.PARKED
	
	delivery_truck.set_truck_lights.rpc(false)
	delivery_truck.set_engine_driving_pitch.rpc(false)
	delivery_truck.fade_engine_loop.rpc()
	delivery_truck.play_horn.rpc()
	delivery_truck.set_delivery_available(true)

	StockOrderManager.process_due_deliveries()

	delivery_truck.set_delivery_available(false)

	delivery_truck._set_door_open(true)

	_broadcast_state(true)

	print("DeliveryTruck: Parked")

	truck_arrived.emit()

	if test_delivery:
		await get_tree().create_timer(test_park_duration).timeout
		depart()


func _reset_truck() -> void:
	path_follow.progress = 0.0
	_network_progress = 0.0
	
	delivery_truck.set_delivery_available(false)
	path_follow.reset_physics_interpolation()

	current_state = TruckState.IDLE


# ==================== Engine Starting ====================


func _start_engine(for_departure: bool) -> void:
	_starting_for_departure = for_departure
	_engine_crossfade_started = false

	_audio_state_timer = (
		delivery_truck.get_engine_start_duration()
	)

	current_state = TruckState.STARTING_ENGINE

	delivery_truck.play_engine_start.rpc()

	_broadcast_state(true)

	print("DeliveryTruck: Starting engine")


func _process_starting_engine(delta: float) -> void:
	if _starting_for_departure:
		if not delivery_truck.is_cargo_clear():
			_cancel_departure()
			return

	_audio_state_timer -= delta

	if not _engine_crossfade_started:
		if _audio_state_timer <= delivery_truck.engine_crossfade_duration:
			_engine_crossfade_started = true

			delivery_truck.play_engine_loop.rpc()

	if _audio_state_timer > 0.0:
		return

	if _starting_for_departure:
		current_state = TruckState.DEPARTING
		print("DeliveryTruck: Departing")
	else:
		current_state = TruckState.ARRIVING
		print("DeliveryTruck: Arriving")

	delivery_truck.set_engine_driving_pitch.rpc(true)
	delivery_truck.set_brake_lights.rpc(false)

	_broadcast_state(true)


# ==================== Departure Audio ====================


func _start_departure_horn() -> void:
	current_state = TruckState.DEPARTURE_HORN

	_audio_state_timer = (
		delivery_truck.get_horn_duration()
	)

	delivery_truck.set_truck_lights.rpc(true)
	delivery_truck.play_horn.rpc()

	_broadcast_state(true)


func _process_departure_horn(delta: float) -> void:
	if not delivery_truck.is_cargo_clear():
		_cancel_departure()
		return

	_audio_state_timer -= delta

	if _audio_state_timer > 0.0:
		return

	_start_engine(true)


func _cancel_departure() -> void:
	delivery_truck.stop_engine_audio.rpc()
	delivery_truck._set_door_open(true)
	delivery_truck.set_truck_lights.rpc(false)

	_audio_state_timer = 0.0
	_starting_for_departure = false

	current_state = TruckState.WAITING_TO_DEPART

	_broadcast_state(true)

	print("DeliveryTruck: Departure interrupted")
