extends Node3D
class_name VehicleTrafficManager


@export var vehicles_container: Node3D


var manoeuvring_vehicle: AIVehicle = null

var departure_queue: Array[AIVehicle] = []
var arrival_allowed: bool = true

# Departure requests

func request_departure(vehicle: AIVehicle) -> bool:
	if not multiplayer.is_server():
		return false

	_cleanup_reservations()

	if manoeuvring_vehicle == vehicle:
		return true

	if not departure_queue.has(vehicle):
		departure_queue.append(vehicle)

	if is_instance_valid(manoeuvring_vehicle):
		return false

	# Vehicles depart in the order they requested permission.
	if departure_queue.front() != vehicle:
		return false

	if not _is_road_clear(vehicle):
		return false

	arrival_allowed = false
	manoeuvring_vehicle = vehicle
	departure_queue.pop_front()

	print(
		"TrafficManager: Departure granted to ",
		vehicle.name
	)

	return true


func try_release_departure(vehicle: AIVehicle) -> void:
	if manoeuvring_vehicle != vehicle:
		return

	if vehicle.current_state != AIVehicle.State.DEPARTING:
		return

	for node: Node in get_tree().get_nodes_in_group("parking_spots"):
		var spot: ParkingSpot = node as ParkingSpot

		if spot == null:
			continue

		if spot.traffic_detection_area.overlaps_body(vehicle):
			return

	release_departure(vehicle)


func release_departure(vehicle: AIVehicle) -> void:
	departure_queue.erase(vehicle)

	if manoeuvring_vehicle == vehicle:
		manoeuvring_vehicle = null
		arrival_allowed = true

		print("TrafficManager: Road reservation released.")


# Traffic checks

func can_spawn_vehicle() -> bool:
	_cleanup_reservations()

	if is_instance_valid(manoeuvring_vehicle):
		return false

	if departure_queue.is_empty():
		return true

	return arrival_allowed


func notify_vehicle_spawned() -> void:
	arrival_allowed = false


func _is_road_clear(requesting_vehicle: AIVehicle) -> bool:
	if not is_instance_valid(vehicles_container):
		return false

	for node: Node in vehicles_container.get_children():
		var vehicle: AIVehicle = node as AIVehicle

		if vehicle == null:
			continue

		if vehicle == requesting_vehicle:
			continue

		match vehicle.current_state:
			AIVehicle.State.PARKED:
				continue

			AIVehicle.State.WAITING_TO_DEPART:
				continue

			AIVehicle.State.DEPARTING:
				if vehicle != manoeuvring_vehicle:
					continue

		return false

	return true


# Cleanup

func _cleanup_reservations() -> void:
	if not is_instance_valid(manoeuvring_vehicle):
		manoeuvring_vehicle = null

	for i: int in range(departure_queue.size() - 1, -1, -1):
		if not is_instance_valid(departure_queue[i]):
			departure_queue.remove_at(i)
