extends AIVehicle
class_name CourierVehicle


@export_group("Courier Colours")
@export var courier_body_colour: Color = Color("#FFFFFF")
@export var courier_trim_colour: Color = Color("#202024")

@export_group("Courier Patience")
@export var maximum_wait_time: float = 90.0
@export var horn_reminder_interval: float = 30.0

@export_group("Interaction")
@export var interaction_distance: float = 2.1
@export var prompt_height_offset: float = 0.5

@onready var horn: AudioStreamPlayer3D = $Audio/Horn
@onready var courier_label: Label3D = $CourierLabel
@onready var interaction_shape: CollisionShape3D = $DeliverBagArea/CollisionShape3D

var _interaction_enabled: bool = false
var _patience_remaining: float = 0.0
var _reminder_remaining: float = 0.0


# Vehicle appearance

func _apply_vehicle_colour() -> void:
	if car_material != null:
		car_material.albedo_color = courier_body_colour

	if trim_material != null:
		trim_material.albedo_color = courier_trim_colour


# Courier arrival

func _finish_parking() -> void:
	super._finish_parking()

	_patience_remaining = maximum_wait_time
	_reminder_remaining = horn_reminder_interval

	if courier_order_id >= 0:
		_play_courier_horn.rpc(true)


# Courier audio and notification

@rpc("authority", "call_local", "reliable")
func _play_courier_horn(is_arrival: bool) -> void:
	horn.play()

	if is_arrival:
		OrderManager.notify_courier_arrived(courier_order_id)


# Courier visuals

func _update_vehicle_visuals() -> void:
	super._update_vehicle_visuals()

	_update_courier_label()
	_update_interaction_state()


func _update_courier_label() -> void:
	var should_show: bool = can_accept_delivery()

	if courier_label.visible == should_show:
		return

	courier_label.visible = should_show

	if should_show:
		courier_label.text = "Order #%03d" % courier_order_id


func _update_parked(delta: float) -> void:
	super._update_parked(delta)

	if not multiplayer.is_server():
		return

	if not can_accept_delivery():
		return

	_patience_remaining -= delta

	if _patience_remaining <= 0.0:
		OrderManager.cancel_packed_order(courier_order_id)

		depart()
		return

	if horn_reminder_interval <= 0.0:
		return

	_reminder_remaining -= delta

	if _reminder_remaining <= 0.0:
		_reminder_remaining = horn_reminder_interval

		_play_courier_horn.rpc(false)


# Interaction

func can_accept_delivery() -> bool:
	return (
		courier_order_id >= 0
		and current_state == State.PARKED
	)


func _update_interaction_state() -> void:
	var should_enable: bool = can_accept_delivery()

	if _interaction_enabled == should_enable:
		return

	_interaction_enabled = should_enable

	interaction_shape.set_deferred(
		"disabled",
		not should_enable
	)


func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not is_instance_valid(player):
		return ""

	if not can_accept_delivery():
		return ""

	if not is_instance_valid(player.held_order_bag):
		return ""

	var held_order_id: int = player.network_held_order_bag_id

	if held_order_id != courier_order_id:
		return "Wrong Order - Requires #%03d" % courier_order_id

	return "Deliver Order #%03d" % courier_order_id


func get_interaction_prompt_offset() -> Vector3:
	return Vector3.UP * prompt_height_offset


func request_interact(player: CharacterBody3D) -> void:
	if not is_instance_valid(player):
		return

	if not player.is_multiplayer_authority():
		return

	if not can_accept_delivery():
		return

	if not is_instance_valid(player.held_order_bag):
		return

	player.request_deliver_order_bag(self)


func is_within_interaction_distance(
	world_position: Vector3
) -> bool:
	var shape: BoxShape3D = interaction_shape.shape as BoxShape3D

	if shape == null:
		return false

	var local_position: Vector3 = (
		interaction_shape.to_local(world_position)
	)

	var half_size: Vector3 = shape.size * 0.5

	var closest_point: Vector3 = local_position.clamp(
		-half_size,
		half_size
	)

	var distance: float = world_position.distance_to(
		interaction_shape.to_global(closest_point)
	)

	return distance <= interaction_distance


# Server delivery

func server_accept_order_bag(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	if not can_accept_delivery():
		return false

	if not is_instance_valid(assigned_parking_spot):
		return false

	if order_id != courier_order_id:
		return false

	var order: OrderData = OrderManager.get_order(order_id)

	if not OrderManager.complete_order(order):
		return false

	depart()

	print(
		"COURIER: Successfully collected order #",
		order_id
	)

	return true
