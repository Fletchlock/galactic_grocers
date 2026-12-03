extends Path3D
class_name TruckPath


signal truck_arrived
signal truck_departed


enum TruckState {
	IDLE,
	ARRIVING,
	PARKED,
	DEPARTING
}


@export_group("Movement")
@export var arrival_speed: float = 5.0
@export var departure_speed: float = 5.0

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

	if test_delivery:
		await get_tree().create_timer(test_start_delay).timeout
		start_delivery()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	match current_state:
		TruckState.ARRIVING:
			_process_arrival(delta)

		TruckState.DEPARTING:
			_process_departure(delta)


# Delivery Control

func start_delivery() -> void:
	if not multiplayer.is_server():
		return

	if current_state != TruckState.IDLE:
		return

	current_state = TruckState.ARRIVING

	print("DeliveryTruck: Arriving")


func depart() -> void:
	if not multiplayer.is_server():
		return

	if current_state != TruckState.PARKED:
		return

	current_state = TruckState.DEPARTING

	print("DeliveryTruck: Departing")


# Movement

func _process_arrival(delta: float) -> void:
	path_follow.progress = move_toward(
		path_follow.progress,
		_stop_progress,
		arrival_speed * delta
	)

	if is_equal_approx(path_follow.progress, _stop_progress):
		_on_truck_arrived()


func _process_departure(delta: float) -> void:
	path_follow.progress = move_toward(
		path_follow.progress,
		_end_progress,
		departure_speed * delta
	)

	if is_equal_approx(path_follow.progress, _end_progress):
		_reset_truck()

		print("DeliveryTruck: Departed")

		truck_departed.emit()


# State Changes

func _on_truck_arrived() -> void:
	current_state = TruckState.PARKED

	print("DeliveryTruck: Parked")

	truck_arrived.emit()

	if test_delivery:
		await get_tree().create_timer(test_park_duration).timeout
		depart()


func _reset_truck() -> void:
	path_follow.progress = 0.0
	path_follow.reset_physics_interpolation()

	current_state = TruckState.IDLE
