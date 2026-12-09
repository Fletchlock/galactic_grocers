extends Node3D


@export_group("Vehicle")
@export var vehicle_scene: PackedScene
@export var vehicles_container: Node3D

@export_group("Road Paths")
@export var left_to_right: Path3D
@export var right_to_left: Path3D

@export_group("Spawning")
@export var max_vehicles: int = 5
@export var spawn_interval: float = 5.0


var _spawn_timer: float = 0.0


func _ready() -> void:
	_spawn_timer = spawn_interval


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if vehicles_container == null:
		return

	if vehicles_container.get_child_count() >= max_vehicles:
		return

	_spawn_timer += delta

	if _spawn_timer >= spawn_interval:
		_spawn_timer = 0.0
		_spawn_vehicle()


func _spawn_vehicle() -> void:
	if vehicle_scene == null:
		return

	if not _has_available_parking_spot():
		return

	var vehicle: AIVehicle = vehicle_scene.instantiate() as AIVehicle

	if vehicle == null:
		push_warning("VehicleSpawner: Invalid vehicle scene.")
		return

	vehicle.left_to_right = left_to_right
	vehicle.right_to_left = right_to_left
	vehicle.loop_driving = false

	vehicles_container.add_child(vehicle)

	print("VehicleSpawner: Vehicle spawned.")


func _has_available_parking_spot() -> bool:
	for node: Node in get_tree().get_nodes_in_group("parking_spots"):
		var spot: ParkingSpot = node as ParkingSpot

		if spot != null and spot.is_available():
			return true

	return false
