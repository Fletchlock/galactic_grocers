extends Node3D
class_name ParkingSpot


enum State {
	AVAILABLE,
	RESERVED,
	OCCUPIED
}


@onready var arrive_from_left: Path3D = $ArriveFromLeft
@onready var arrive_from_right: Path3D = $ArriveFromRight
@onready var park_point: Marker3D = $ParkPoint
@onready var shopper_point: Marker3D = $ShopperPoint
@onready var traffic_detection_area: Area3D = $TrafficDetectionArea


var current_state: State = State.AVAILABLE
var assigned_vehicle: Node3D = null


# Initialization

func _ready() -> void:
	add_to_group("parking_spots")


# Parking availability

func is_available() -> bool:
	return current_state == State.AVAILABLE


func reserve(vehicle: Node3D) -> bool:
	if not is_available():
		return false

	assigned_vehicle = vehicle
	current_state = State.RESERVED

	return true


func occupy() -> void:
	if current_state == State.RESERVED:
		current_state = State.OCCUPIED


func release() -> void:
	assigned_vehicle = null
	current_state = State.AVAILABLE


# Path selection

func get_arrival_path(from_left: bool) -> Path3D:
	if from_left:
		return arrive_from_left

	return arrive_from_right


func get_departure_path(from_left: bool) -> Path3D:
	if from_left:
		return arrive_from_right

	return arrive_from_left


# Traffic detection

func is_traffic_clear() -> bool:
	for body: Node3D in traffic_detection_area.get_overlapping_bodies():
		if body == assigned_vehicle:
			continue

		var vehicle: AIVehicle = body as AIVehicle

		if vehicle == null:
			continue

		if vehicle.current_state == AIVehicle.State.PARKED:
			continue

		if vehicle.current_state == AIVehicle.State.WAITING_TO_DEPART:
			continue

		return false

	return true
