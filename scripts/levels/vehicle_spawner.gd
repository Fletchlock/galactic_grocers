extends Node3D


@export_group("Vehicle")
@export var vehicle_scene: PackedScene
@export var vehicles_container: Node3D

@export_group("Road Paths")
@export var left_to_right: Path3D
@export var right_to_left: Path3D

@export_group("Spawning")
@export var max_vehicles: int = 5

@export_group("Traffic")
@export var traffic_manager: VehicleTrafficManager


func _ready() -> void:
	add_to_group("vehicle_spawner")


func can_spawn_vehicle() -> bool:
	if not multiplayer.is_server():
		return false

	if not DayManager.store_open:
		return false

	if vehicle_scene == null:
		return false

	if not is_instance_valid(vehicles_container):
		return false

	if vehicles_container.get_child_count() >= max_vehicles:
		return false

	if is_instance_valid(traffic_manager):
		if not traffic_manager.can_spawn_vehicle():
			return false

	if not _has_available_parking_spot():
		return false

	return true


func spawn_vehicle() -> bool:
	if not can_spawn_vehicle():
		return false

	var vehicle: AIVehicle = vehicle_scene.instantiate() as AIVehicle

	if vehicle == null:
		push_warning("VehicleSpawner: Invalid vehicle scene.")
		return false

	vehicle.left_to_right = left_to_right
	vehicle.right_to_left = right_to_left
	vehicle.loop_driving = false
	vehicle.auto_depart = false
	vehicle.traffic_manager = traffic_manager
	
	vehicle.network_colour_index = randi_range(
		0,
		AIVehicle.CAR_COLOURS.size() - 1
	)
	
	if not vehicle.body_meshes.is_empty():
		vehicle.network_body_index = randi_range(
			0,
			vehicle.body_meshes.size() - 1
		)
	
	vehicle.destination_reached.connect(
		_on_vehicle_parked.bind(vehicle),
		CONNECT_ONE_SHOT
	)

	# Reserve capacity for the incoming customer.
	vehicle.add_to_group("pending_vehicle_shoppers")

	vehicles_container.add_child(vehicle, true)

	if is_instance_valid(traffic_manager):
		traffic_manager.notify_vehicle_spawned()

	print("VehicleSpawner: Vehicle spawned.")

	return true


func _has_available_parking_spot() -> bool:
	for node: Node in get_tree().get_nodes_in_group("parking_spots"):
		var spot: ParkingSpot = node as ParkingSpot

		if spot != null and spot.is_available():
			return true

	return false


func _on_vehicle_parked(vehicle: AIVehicle) -> void:
	if not multiplayer.is_server():
		return

	if not is_instance_valid(vehicle):
		return

	# The vehicle is no longer an incoming customer.
	vehicle.remove_from_group("pending_vehicle_shoppers")

	# Do not spawn new customers after closing.
	if not DayManager.store_open:
		vehicle.depart()
		return

	var shopper_spawner: Node = (
		get_tree().get_first_node_in_group("shopper_spawner")
	)

	if not is_instance_valid(shopper_spawner):
		push_warning("VehicleSpawner: ShopperSpawner not found.")
		vehicle.depart()
		return

	var shopper_spawned: bool = shopper_spawner.spawn_vehicle_shopper(
		vehicle
	)

	if not shopper_spawned:
		vehicle.depart()
