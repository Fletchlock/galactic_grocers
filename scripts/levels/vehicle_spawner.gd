extends Node3D


@export_group("Vehicle")
@export var vehicle_scene: PackedScene
@export var courier_scene: PackedScene
@export var vehicles_container: Node3D

@export_group("Road Paths")
@export var left_to_right: Path3D
@export var right_to_left: Path3D

@export_group("Spawning")
@export var max_vehicles: int = 5

@export_group("Traffic")
@export var traffic_manager: VehicleTrafficManager

@export_group("Couriers")
@export var courier_manager: CourierManager


var _pending_courier: AIVehicle = null
var _courier_check_timer: float = 0.0


# Initialization

func _ready() -> void:
	add_to_group("vehicle_spawner")


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if not is_instance_valid(courier_manager):
		return

	if not courier_manager.has_waiting_courier():
		return

	if is_instance_valid(_pending_courier):
		return

	_courier_check_timer -= delta

	if _courier_check_timer > 0.0:
		return

	_courier_check_timer = 0.5

	_try_dispatch_courier()


# Spawn validation

func can_spawn_vehicle() -> bool:
	if not DayManager.store_open:
		return false

	# Waiting couriers get priority over shoppers.
	if is_instance_valid(courier_manager):
		if courier_manager.has_waiting_courier():
			return false

	return _can_spawn_vehicle()


func _can_spawn_vehicle(is_courier: bool = false) -> bool:
	if not multiplayer.is_server():
		return false

	if is_courier:
		if courier_scene == null:
			return false
	else:
		if vehicle_scene == null:
			return false

	if not is_instance_valid(vehicles_container):
		return false

	if vehicles_container.get_child_count() >= max_vehicles:
		return false

	if is_instance_valid(traffic_manager):
		if not traffic_manager.can_spawn_vehicle():
			return false

	return not _get_available_parking_spots().is_empty()


# Shopper spawning

func spawn_vehicle() -> bool:
	if not can_spawn_vehicle():
		return false

	return _spawn_vehicle() != null


# Courier spawning

func _try_dispatch_courier() -> void:
	if not _can_spawn_vehicle(true):
		return

	var order_id: int = courier_manager.get_next_order_id()

	if order_id < 0:
		return

	var order: OrderData = OrderManager.get_order(order_id)

	if order == null or order.state != OrderData.OrderState.PACKED:
		courier_manager.mark_dispatched(order_id)
		return

	_pending_courier = _spawn_vehicle(order_id)


func _on_courier_route_started(vehicle: AIVehicle) -> void:
	if is_instance_valid(courier_manager):
		courier_manager.mark_dispatched(
			vehicle.courier_order_id
		)

	_pending_courier = null

	print(
		"COURIER: Dispatched for order #",
		vehicle.courier_order_id
	)


# Shared vehicle spawning

func _spawn_vehicle(order_id: int = -1) -> AIVehicle:
	var available_spots: Array[ParkingSpot] = (
		_get_available_parking_spots()
	)

	if available_spots.is_empty():
		return null

	var is_courier: bool = order_id >= 0

	var spawn_scene: PackedScene = (
		courier_scene if is_courier else vehicle_scene
	)

	if spawn_scene == null:
		return null

	var instance: Node = spawn_scene.instantiate()
	var vehicle: AIVehicle = instance as AIVehicle

	if vehicle == null:
		instance.free()
		push_warning("VehicleSpawner: Invalid vehicle scene.")
		return null

	var spot: ParkingSpot = available_spots.pick_random()

	if not spot.reserve(vehicle):
		vehicle.free()
		return null

	vehicle.assigned_parking_spot = spot
	vehicle.courier_order_id = order_id

	vehicle.left_to_right = left_to_right
	vehicle.right_to_left = right_to_left
	vehicle.loop_driving = false
	vehicle.auto_depart = false
	vehicle.traffic_manager = traffic_manager

	# Only randomize regular shopper vehicles.
	if not is_courier:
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

	if is_courier:
		vehicle.route_started.connect(
			_on_courier_route_started.bind(vehicle),
			CONNECT_ONE_SHOT
		)
	else:
		vehicle.add_to_group("pending_vehicle_shoppers")

	vehicles_container.add_child(vehicle, true)

	if is_instance_valid(traffic_manager):
		traffic_manager.notify_vehicle_spawned()

	print("VehicleSpawner: Vehicle spawned.")

	return vehicle


# Parking availability

func _get_available_parking_spots() -> Array[ParkingSpot]:
	var available_spots: Array[ParkingSpot] = []

	for node: Node in get_tree().get_nodes_in_group("parking_spots"):
		var spot: ParkingSpot = node as ParkingSpot

		if spot != null and spot.is_available():
			available_spots.append(spot)

	return available_spots


# Vehicle arrival

func _on_vehicle_parked(vehicle: AIVehicle) -> void:
	if not multiplayer.is_server():
		return

	if not is_instance_valid(vehicle):
		return

	# Couriers remain parked until their order is delivered.
	if vehicle.courier_order_id >= 0:
		print(
			"COURIER: Arrived for order #",
			vehicle.courier_order_id
		)
		return

	vehicle.remove_from_group("pending_vehicle_shoppers")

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

	var shopper_spawned: bool = (
		shopper_spawner.spawn_vehicle_shopper(vehicle)
	)

	if not shopper_spawned:
		vehicle.depart()
