extends Node3D


@export var cargo_clear_area: Area3D

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var door_animation_player: AnimationPlayer = $delivery_truck_door_baked/AnimationPlayer
@onready var door_collision: CollisionShape3D = $AnimatableBody3D/DoorCollisionShape3D
@onready var delivery_cargo_area: DeliveryCargoArea = $DeliveryCargoArea


const DOOR_ANIMATION: String = "door_open"
const WHEEL_ANIMATION: String = "truck_wheel_rotation"
const MOVEMENT_THRESHOLD: float = 0.01


var door_is_open: bool = false
var _previous_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	_previous_position = global_position

	if not door_animation_player.animation_finished.is_connected(_on_door_animation_finished):
		door_animation_player.animation_finished.connect(_on_door_animation_finished)


func _physics_process(delta: float) -> void:
	var movement_speed: float = global_position.distance_to(_previous_position) / delta
	var is_moving: bool = movement_speed > MOVEMENT_THRESHOLD

	_update_wheel_animation(is_moving)

	_previous_position = global_position


# Delivery Control

func set_delivery_available(value: bool) -> void:
	if not multiplayer.is_server():
		return

	delivery_cargo_area.set_available(value)


# Wheel Animation

func _update_wheel_animation(is_moving: bool) -> void:
	if is_moving:
		if not animation_player.is_playing():
			animation_player.play(WHEEL_ANIMATION)
	else:
		if animation_player.is_playing():
			animation_player.pause()


# Door Animation

func _set_door_open(open: bool) -> void:
	if not multiplayer.is_server():
		return

	if door_is_open == open:
		return

	door_is_open = open
	_sync_door_state.rpc(open)


@rpc("authority", "call_local", "reliable")
func _sync_door_state(open: bool) -> void:
	door_is_open = open

	door_collision.set_deferred("disabled", true)

	if open:
		door_animation_player.play(DOOR_ANIMATION)
	else:
		door_animation_player.play_backwards(DOOR_ANIMATION)


func _on_door_animation_finished(anim_name: StringName) -> void:
	if anim_name != DOOR_ANIMATION:
		return

	door_collision.set_deferred("disabled", door_is_open)


# Departure Safety

func has_cargo_boxes() -> bool:
	if not is_instance_valid(cargo_clear_area):
		return true

	for area: Area3D in cargo_clear_area.get_overlapping_areas():
		var box: RestockBox = area.get_parent() as RestockBox

		if box == null:
			continue

		if box.is_in_group("restock_boxes"):
			if not box.is_queued_for_deletion():
				return true

	return false


func is_cargo_clear() -> bool:
	if not is_instance_valid(cargo_clear_area):
		return false

	if has_cargo_boxes():
		return false

	for body: Node3D in cargo_clear_area.get_overlapping_bodies():
		if body.is_in_group("player"):
			return false

		if body.is_in_group("blocks_truck_departure"):
			return false

	return true


func is_door_closed() -> bool:
	return not door_is_open and not door_animation_player.is_playing()
