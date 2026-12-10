extends Node3D
class_name VehicleTrafficManager


@export var vehicles_container: Node3D

@export_group("Traffic Clearance")
@export var departure_safety_time: float = 1.5
@export var vehicle_clearance_margin: float = 2.0
@export var route_check_interval: float = 0.5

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

	var spot: ParkingSpot = requesting_vehicle.assigned_parking_spot

	if not is_instance_valid(spot):
		return false

	if not spot.is_traffic_clear():
		return false

	var clearance_time: float = _get_departure_clearance_time(
		requesting_vehicle
	)

	for node: Node in vehicles_container.get_children():
		var vehicle: AIVehicle = node as AIVehicle

		if vehicle == null or vehicle == requesting_vehicle:
			continue

		match vehicle.current_state:
			AIVehicle.State.PARKED:
				continue

			AIVehicle.State.WAITING_TO_DEPART:
				continue

			AIVehicle.State.ARRIVING, AIVehicle.State.PARKING:
				if _arrival_conflicts(
					vehicle,
					spot,
					clearance_time
				):
					return false

				continue

			AIVehicle.State.DEPARTING:
				if vehicle != manoeuvring_vehicle:
					continue

		return false

	return true


func _get_departure_clearance_time(vehicle: AIVehicle) -> float:
	var spot: ParkingSpot = vehicle.assigned_parking_spot

	var path: Path3D = spot.get_departure_path(
		vehicle.arriving_from_left
	)

	if not is_instance_valid(path) or path.curve == null:
		return INF

	var reverse_distance: float = path.curve.get_baked_length()
	var reverse_speed: float = maxf(vehicle.reversing_speed, 0.01)

	var travel_time: float = reverse_distance / reverse_speed

	var acceleration_time: float = (
		reverse_speed / maxf(vehicle.acceleration, 0.01)
	)

	var braking_time: float = (
		reverse_speed / maxf(vehicle.braking, 0.01)
	)

	return (
		travel_time
		+ acceleration_time
		+ braking_time
		+ vehicle.shift_delay
		+ departure_safety_time
	)


func _arrival_conflicts(
	vehicle: AIVehicle,
	spot: ParkingSpot,
	clearance_time: float
) -> bool:

	if not is_instance_valid(vehicle.road_path):
		return true

	if not is_instance_valid(vehicle.parking_path):
		return true

	var area: Area3D = spot.traffic_detection_area

	if area.overlaps_body(vehicle):
		return true

	var maximum_speed: float = maxf(
		vehicle.current_speed,
		maxf(vehicle.driving_speed, vehicle.parking_speed)
	)

	var lookahead_distance: float = (
		maximum_speed * clearance_time
	)

	var start_progress: float = vehicle.route_progress

	var end_progress: float = minf(
		start_progress + lookahead_distance,
		vehicle.route_length
	)

	var sample_progress: float = start_progress
	var sample_interval: float = maxf(route_check_interval, 0.1)

	while sample_progress < end_progress:
		var sample_position: Vector3 = vehicle._get_route_position(
			sample_progress
		)

		if _is_inside_traffic_area(sample_position, area):
			return true

		sample_progress += sample_interval

	# Check the final sample as well.
	var final_position: Vector3 = vehicle._get_route_position(
		end_progress
	)

	return _is_inside_traffic_area(final_position, area)


func _is_inside_traffic_area(
	world_position: Vector3,
	area: Area3D
) -> bool:

	var found_box: bool = false

	for child: Node in area.get_children():
		var collision: CollisionShape3D = child as CollisionShape3D

		if collision == null or collision.disabled:
			continue

		var box: BoxShape3D = collision.shape as BoxShape3D

		if box == null:
			continue

		found_box = true

		var local_position: Vector3 = collision.to_local(
			world_position
		)

		var half_size: Vector3 = box.size * 0.5

		half_size.x += vehicle_clearance_margin
		half_size.z += vehicle_clearance_margin

		if (
			absf(local_position.x) <= half_size.x
			and absf(local_position.z) <= half_size.z
		):
			return true

	# Conservatively block if no valid box shape was found.
	return not found_box


# Cleanup

func _cleanup_reservations() -> void:
	if not is_instance_valid(manoeuvring_vehicle):
		manoeuvring_vehicle = null

	for i: int in range(departure_queue.size() - 1, -1, -1):
		if not is_instance_valid(departure_queue[i]):
			departure_queue.remove_at(i)
