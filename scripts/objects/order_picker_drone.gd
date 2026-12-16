extends Node3D
class_name OrderPickerDrone


# ============================================================
# ENUMS
# ============================================================

enum DroneState {
	IDLE,
	FLYING,
	PAUSED,
	RETURNING,
	DELIVERING,
	UNLOADING
}

enum TravelDirection {
	NONE,
	TO_STORE,
	FROM_STORE
}


# ============================================================
# CONSTANTS
# ============================================================

const BEAM_AUDIO_FADE_SPEED: float = 120.0
const BEAM_AUDIO_SILENT_DB: float = -60.0
const EMISSIVE_SURFACE_INDEX: int = 3


# ============================================================
# EXPORTS
# ============================================================

@export_group("Drone Settings")
@export var drone_enabled: bool = false:
	set(value):
		if drone_enabled == value:
			return

		drone_enabled = value

		if is_node_ready():
			_update_enabled_visuals()

@export var interaction_prompt_height: float = 0.5

@export_group("Flight Settings")
@export var flight_height: float = 3.0
@export var flight_speed: float = 3.5
@export var acceleration: float = 3.5
@export var braking_distance: float = 2.0
@export var rotation_speed: float = 4.0
@export var arrival_distance: float = 0.20
@export var pause_duration: float = 3.5

@export_group("Flight Sway")
@export var max_pitch: float = 15.0
@export var max_roll: float = 15.0
@export var sway_response: float = 4.0
@export var sway_damping: float = 2.0

@export_group("Idle Hover")
@export var hover_height: float = 0.08
@export var hover_speed: float = 1.8
@export var hover_pitch: float = 2.0
@export var hover_roll: float = 3.0
@export var hover_blend_speed: float = 3.0

@export_group("Doorway Navigation")
@export var door_inside: Marker3D
@export var door_outside: Marker3D
@export var order_delivery_point: Marker3D
@export var doorway_speed: float = 1.8
@export var doorway_arrival_distance: float = 0.25

@export_group("Tractor Beam")
@export var beam_activation_time: float = 0.35
@export var beam_deactivation_time: float = 0.40

@export_group("Product Pickup")
@export var pickup_duration: float = 1.7
@export var pickup_gap: float = 0.25
@export var pickup_rotation_speed: float = 2.0
@export var pickup_end_scale: float = 0.15
@export_range(0.1, 0.8, 0.05) var pickup_centering_fraction: float = 0.30

@export_group("Product Delivery")
@export var delivery_duration: float = 2.0
@export var delivery_gap: float = 0.35
@export var delivery_start_scale: float = 0.15
@export var return_home_delay: float = 1.0

@export_group("Order Automation")
@export var order_check_interval: float = 1.0

@export_group("Multiplayer")
@export var interpolation_speed: float = 12.0

@export var network_position: Vector3 = Vector3.ZERO
@export var network_rotation_y: float = 0.0
@export var network_sway_pitch: float = 0.0
@export var network_sway_roll: float = 0.0
@export var network_beam_active: bool = false
@export var network_is_idle: bool = true


# ============================================================
# NODE REFERENCES
# ============================================================

@onready var drone_visual: Node3D = $DroneVisual
@onready var drone_mesh: MeshInstance3D = $DroneVisual/MeshInstance3D
@onready var ride_platform: AnimatableBody3D = $RidePlatform
@onready var toggle_active_area: Area3D = $ToggleActiveArea

# Tractor beam
@onready var tractor_beam: Node3D = $DroneVisual/TractorBeam
@onready var beam_cone: MeshInstance3D = $DroneVisual/TractorBeam/BeamCone
@onready var energy_rings: MeshInstance3D = $DroneVisual/TractorBeam/EnergyRings

# Audio
@onready var beam_normal_audio: AudioStreamPlayer3D = $DroneVisual/BeamNormalAudio
@onready var beam_inside_audio: AudioStreamPlayer3D = $DroneVisual/BeamInsideAudio
@onready var idle_start_audio: AudioStreamPlayer3D = $DroneVisual/IdleStartAudio
@onready var idle_loop_audio: AudioStreamPlayer3D = $DroneVisual/IdleLoopAudio
@onready var idle_loop_timer: Timer = $DroneVisual/IdleLoopTimer

# ============================================================
# DRONE STATE
# ============================================================

var state: DroneState = DroneState.IDLE
var _emissive_material: BaseMaterial3D = null


# ============================================================
# FLIGHT STATE
# ============================================================

var home_position: Vector3
var target_position: Vector3

var current_speed: float = 0.0
var current_target_index: int = 0

var product_points: Array[Vector3] = []

var travel_direction: TravelDirection = TravelDirection.NONE
var doorway_stage: int = 0


# ============================================================
# FLIGHT SWAY STATE
# ============================================================

var sway_pitch: float = 0.0
var sway_roll: float = 0.0

var pitch_velocity: float = 0.0
var roll_velocity: float = 0.0

var previous_velocity: Vector3 = Vector3.ZERO

var hover_time: float = 0.0
var hover_blend: float = 0.0

var drone_visual_rest_position: Vector3 = Vector3.ZERO

# ============================================================
# ORDER STATE
# ============================================================

var active_order_id: int = -1
var order_check_timer: float = 0.0

var route_displays: Array[Node3D] = []

# Product resource path -> quantity
var collected_products: Dictionary = {}


# ============================================================
# TRACTOR BEAM STATE
# ============================================================

var beam_extension: float = 0.0

var players_in_beam: Array[Node3D] = []

var beam_audio_playing: bool = false
var beam_audio_started: bool = false


# ============================================================
# PRODUCT COLLECTION STATE
# ============================================================

var pickup_remaining: int = 0
var pickup_interval_timer: float = 0.0
var pickup_finishing: bool = false

var pickup_item_duration: float = 0.0
var pickup_interval_duration: float = 0.0

var pause_timer: float = 0.0


# ============================================================
# PRODUCT PICKUP VISUAL STATE
# ============================================================

var pickup_product: MeshInstance3D = null

var pickup_elapsed: float = 0.0
var pickup_start_position: Vector3 = Vector3.ZERO
var pickup_animation_duration: float = 0.0


# ============================================================
# PRODUCT DELIVERY STATE
# ============================================================

var delivery_grid: OrderGrid = null
var delivery_product_path: String = ""

var delivery_timer: float = 0.0
var delivery_waiting: bool = false


# ============================================================
# PRODUCT DELIVERY VISUAL STATE
# ============================================================

var delivery_visual: MeshInstance3D = null

var delivery_visual_elapsed: float = 0.0

var delivery_start_transform: Transform3D
var delivery_end_transform: Transform3D


# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	home_position = global_position

	network_position = global_position
	network_rotation_y = rotation.y

	order_check_timer = 0.0

	if multiplayer.is_server():
		if order_delivery_point == null:
			push_warning("ORDER DRONE: Delivery point is not assigned.")

	_setup_emissive_material()
	_update_enabled_visuals()
	_update_interaction_area()
	drone_visual_rest_position = drone_visual.position
	

# ============================================================
# MAIN PROCESS
# ============================================================

func _physics_process(delta: float) -> void:
	var previous_position: Vector3 = global_position

	if multiplayer.is_server():
		_update_server_state(delta)
	else:
		_update_client_transform(delta)

	var velocity: Vector3 = Vector3.ZERO

	if delta > 0.0:
		velocity = (
			(global_position - previous_position) / delta
		)

	if multiplayer.is_server():
		_update_sway(delta, velocity)

		network_sway_pitch = sway_pitch
		network_sway_roll = sway_roll
	else:
		_update_client_sway(delta)

	_update_idle_hover(delta)
	_update_tractor_beam(delta)
	_update_beam_audio(delta)
	_update_product_pickup(delta)
	_update_delivery_visual(delta)
	_update_ride_platform_rotation()
	_update_interaction_area()


func _update_server_state(delta: float) -> void:
	if state != DroneState.IDLE:
		_check_cancelled_order()

	match state:
		DroneState.IDLE:
			_check_for_order(delta)

		DroneState.FLYING, DroneState.DELIVERING:
			_update_flight(delta)

		DroneState.PAUSED:
			_update_display_collection(delta)

		DroneState.UNLOADING:
			_update_delivery(delta)

		DroneState.RETURNING:
			if delivery_timer > 0.0:
				delivery_timer -= delta
			else:
				_update_flight(delta)

	# Publish authoritative state.
	network_is_idle = state == DroneState.IDLE

	network_position = global_position
	network_rotation_y = rotation.y


# ============================================================
# DRONE ENABLE / DISABLE
# ============================================================

func _setup_emissive_material() -> void:
	if drone_mesh.mesh == null:
		return

	if drone_mesh.mesh.get_surface_count() <= EMISSIVE_SURFACE_INDEX:
		push_warning("ORDER DRONE: Invalid emissive surface index.")
		return

	var material: BaseMaterial3D = (
		drone_mesh.get_active_material(
			EMISSIVE_SURFACE_INDEX
		) as BaseMaterial3D
	)

	if material == null:
		push_warning("ORDER DRONE: Emissive material not found.")
		return

	_emissive_material = material.duplicate() as BaseMaterial3D

	drone_mesh.set_surface_override_material(
		EMISSIVE_SURFACE_INDEX,
		_emissive_material
	)


func _update_enabled_visuals() -> void:
	if _emissive_material != null:
		_emissive_material.emission_enabled = drone_enabled

	if drone_enabled:
		idle_start_audio.play()
		idle_loop_timer.start()
	else:
		idle_loop_timer.stop()
		idle_start_audio.stop()
		idle_loop_audio.stop()


# ============================================================
# PLAYER INTERACTION
# ============================================================

func get_interaction_prompt_for_player(_player: Node3D) -> String:
	if not network_is_idle:
		return ""

	if drone_enabled:
		return "[E] Disable Drone"

	return "[E] Enable Drone"


func get_interaction_prompt_position(
	collision_shape: CollisionShape3D
) -> Vector3:
	return (
		collision_shape.global_position
		+ Vector3.UP * interaction_prompt_height
	)


func request_interact(player: Node3D) -> void:
	if player == null:
		return

	if not player.is_multiplayer_authority():
		return

	if not network_is_idle:
		return

	if multiplayer.is_server():
		_server_set_drone_enabled(not drone_enabled)
	else:
		_request_set_drone_enabled.rpc_id(
			1,
			not drone_enabled
		)


@rpc("any_peer", "call_remote", "reliable")
func _request_set_drone_enabled(enabled: bool) -> void:
	if not multiplayer.is_server():
		return

	var sender_id: int = multiplayer.get_remote_sender_id()

	if not LobbyManager.get_players().has(sender_id):
		return

	_server_set_drone_enabled(enabled)


func _server_set_drone_enabled(enabled: bool) -> void:
	if not multiplayer.is_server():
		return

	if state != DroneState.IDLE:
		return

	if drone_enabled == enabled:
		return

	drone_enabled = enabled
	order_check_timer = order_check_interval

	print(
		"ORDER DRONE: ",
		"Enabled" if drone_enabled else "Disabled"
	)


func _update_interaction_area() -> void:
	if toggle_active_area.get_collision_layer_value(9) == network_is_idle:
		return

	toggle_active_area.set_collision_layer_value(
		9,
		network_is_idle
	)


# ============================================================
# MULTIPLAYER INTERPOLATION
# ============================================================

func _update_client_transform(delta: float) -> void:
	var weight: float = 1.0 - exp(
		-interpolation_speed * delta
	)

	global_position = global_position.lerp(
		network_position,
		weight
	)

	rotation.y = lerp_angle(
		rotation.y,
		network_rotation_y,
		weight
	)


func _update_client_sway(delta: float) -> void:
	var weight: float = 1.0 - exp(
		-interpolation_speed * delta
	)

	sway_pitch = lerpf(
		sway_pitch,
		network_sway_pitch,
		weight
	)

	sway_roll = lerpf(
		sway_roll,
		network_sway_roll,
		weight
	)

	drone_visual.rotation.x = sway_pitch
	drone_visual.rotation.z = sway_roll


# ============================================================
# ORDER AUTOMATION
# ============================================================

func _check_for_order(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if state != DroneState.IDLE:
		return

	# Finish tracking the previous order, even when disabled.
	if active_order_id >= 0:
		var previous_order: OrderData = OrderManager.get_order(
			active_order_id
		)

		if previous_order != null:
			if previous_order.state == OrderData.OrderState.ACTIVE:
				return

		_clear_order_data()

		print("ORDER DRONE: Ready for another order.")

	# Disabled drones cannot accept new orders.
	if not drone_enabled:
		return

	# Wait until the previous drone assignment is released.
	if OrderManager.drone_order_id >= 0:
		return

	order_check_timer -= delta

	if order_check_timer > 0.0:
		return

	order_check_timer = order_check_interval

	if not DayManager.store_open:
		return

	if door_inside == null or door_outside == null:
		return

	if order_delivery_point == null:
		return

	var available_order: OrderData = OrderManager.get_available_order()

	if available_order == null:
		return

	# Validate the route before claiming the order.
	if not _build_order_route(available_order):
		return

	var accepted_order: OrderData = OrderManager.accept_drone_order()

	if accepted_order == null:
		return

	active_order_id = accepted_order.order_id
	collected_products.clear()

	print(
		"ORDER DRONE: Starting route for order #",
		active_order_id,
		" | Displays: ",
		route_displays.size()
	)

	start_route()


func _build_order_route(order: OrderData) -> bool:
	_clear_route()

	if order == null:
		return false

	var displays: Array[Node] = get_tree().get_nodes_in_group(
		"product_displays"
	)

	for item: OrderItem in order.items:
		if item.product == null:
			_clear_route()
			return false

		var display: Node3D = _find_product_display(
			item.product,
			displays
		)

		if display == null:
			push_warning(
				"ORDER DRONE: No display found for "
				+ item.product.resource_path
			)

			_clear_route()
			return false

		var marker: Marker3D = (
			display.get_node("AIShopperPoint") as Marker3D
		)

		var destination: Vector3 = marker.global_position
		destination.y = flight_height

		product_points.append(destination)
		route_displays.append(display)

		print(
			"ORDER DRONE: ",
			item.product.display_name,
			" x",
			item.quantity
		)

	return not product_points.is_empty()


func _find_product_display(
	product: ProductData,
	displays: Array[Node]
) -> Node3D:
	for node: Node in displays:
		var display: Node3D = node as Node3D

		if display == null:
			continue

		if not bool(display.get("is_unlocked")):
			continue

		var data: ProductData = (
			display.get("product_data") as ProductData
		)

		if data == null:
			continue

		if data.resource_path != product.resource_path:
			continue

		var shopper_point: Marker3D = (
			display.get_node_or_null("AIShopperPoint") as Marker3D
		)

		if shopper_point == null:
			continue

		return display

	return null


func _clear_route() -> void:
	product_points.clear()
	route_displays.clear()


func _clear_order_data() -> void:
	active_order_id = -1

	collected_products.clear()
	_clear_route()


# ============================================================
# ORDER CANCELLATION
# ============================================================

func _check_cancelled_order() -> void:
	if not multiplayer.is_server():
		return

	if active_order_id < 0:
		return

	var order: OrderData = OrderManager.get_order(
		active_order_id
	)

	if order != null:
		if order.state == OrderData.OrderState.ACTIVE:
			return

	print(
		"ORDER DRONE: Aborted inactive order #",
		active_order_id
	)

	_clear_order_data()
	_reset_collection_state()
	_reset_delivery_state()
	_stop_beam_audio()

	network_beam_active = false

	_finish_product_pickup.rpc()
	_finish_delivery_visual.rpc()

	_return_home()


# ============================================================
# FLIGHT NAVIGATION
# ============================================================

func start_route() -> void:
	if not multiplayer.is_server():
		return

	if not drone_enabled:
		return

	if state != DroneState.IDLE:
		return

	if product_points.is_empty():
		return

	if door_inside == null or door_outside == null:
		push_warning("Drone doorway markers are not assigned.")
		return

	current_target_index = 0
	current_speed = 0.0

	travel_direction = TravelDirection.TO_STORE
	doorway_stage = 0

	target_position = door_inside.global_position
	state = DroneState.FLYING


func _update_flight(delta: float) -> void:
	var direction: Vector3 = target_position - global_position
	var distance: float = direction.length()

	var using_doorway: bool = (
		travel_direction != TravelDirection.NONE
	)

	# Doorway markers are pass-through waypoints.
	if using_doorway:
		if distance <= doorway_arrival_distance:
			_advance_doorway_route()
			return

	# Product displays and home require a full stop.
	else:
		if distance <= arrival_distance and current_speed <= 0.08:
			_handle_arrival()
			return

	if distance <= 0.0001:
		current_speed = 0.0
		return

	direction = direction.normalized()

	var desired_speed: float = _get_desired_flight_speed(
		distance,
		using_doorway
	)

	current_speed = move_toward(
		current_speed,
		desired_speed,
		acceleration * delta
	)

	var movement: float = minf(
		current_speed * delta,
		distance
	)

	global_position += direction * movement

	_update_flight_rotation(direction, delta)


func _get_desired_flight_speed(
	distance: float,
	using_doorway: bool
) -> float:
	if using_doorway:
		return doorway_speed

	var braking_factor: float = clampf(
		distance / maxf(braking_distance, 0.001),
		0.0,
		1.0
	)

	braking_factor = smoothstep(
		0.0,
		1.0,
		braking_factor
	)

	return flight_speed * braking_factor


func _update_flight_rotation(
	direction: Vector3,
	delta: float
) -> void:
	var horizontal_direction: Vector3 = Vector3(
		direction.x,
		0.0,
		direction.z
	)

	if horizontal_direction.length_squared() <= 0.001:
		return

	var target_yaw: float = atan2(
		-horizontal_direction.x,
		-horizontal_direction.z
	)

	rotation.y = lerp_angle(
		rotation.y,
		target_yaw,
		minf(rotation_speed * delta, 1.0)
	)


func _handle_arrival() -> void:
	current_speed = 0.0

	match state:
		DroneState.DELIVERING:
			_begin_delivery()

		DroneState.RETURNING:
			state = DroneState.IDLE

			print("ORDER DRONE: Returned home.")

		DroneState.FLYING:
			state = DroneState.PAUSED
			network_beam_active = true

			_begin_display_collection()


func _advance_doorway_route() -> void:
	match travel_direction:
		TravelDirection.TO_STORE:
			if doorway_stage == 0:
				doorway_stage = 1
				target_position = door_outside.global_position
			else:
				travel_direction = TravelDirection.NONE
				target_position = product_points[
					current_target_index
				]

		TravelDirection.FROM_STORE:
			if doorway_stage == 0:
				doorway_stage = 1
				target_position = door_inside.global_position
			else:
				travel_direction = TravelDirection.NONE
				target_position = order_delivery_point.global_position
				state = DroneState.DELIVERING


func _next_target() -> void:
	current_target_index += 1

	if current_target_index >= product_points.size():
		travel_direction = TravelDirection.FROM_STORE
		doorway_stage = 0

		target_position = door_outside.global_position
		state = DroneState.FLYING
		return

	target_position = product_points[current_target_index]
	state = DroneState.FLYING


func _return_home(delay: float = 0.0) -> void:
	travel_direction = TravelDirection.NONE
	doorway_stage = 0

	delivery_timer = delay

	state = DroneState.RETURNING
	target_position = home_position
	current_speed = 0.0


# ============================================================
# FLIGHT SWAY
# ============================================================

func _update_sway(delta: float, velocity: Vector3) -> void:
	if delta <= 0.0:
		return

	var acceleration_vector: Vector3 = (
		(velocity - previous_velocity) / delta
	)

	previous_velocity = velocity

	var local_acceleration: Vector3 = (
		global_basis.inverse() * acceleration_vector
	)

	var target_pitch: float = clampf(
		local_acceleration.z * 0.065,
		-deg_to_rad(max_pitch),
		deg_to_rad(max_pitch)
	)

	var target_roll: float = clampf(
		local_acceleration.x * 0.065,
		-deg_to_rad(max_roll),
		deg_to_rad(max_roll)
	)

	pitch_velocity += (
		(target_pitch - sway_pitch)
		* sway_response
		* delta
	)

	roll_velocity += (
		(target_roll - sway_roll)
		* sway_response
		* delta
	)

	pitch_velocity *= exp(-sway_damping * delta)
	roll_velocity *= exp(-sway_damping * delta)

	sway_pitch += pitch_velocity * delta
	sway_roll += roll_velocity * delta

	drone_visual.rotation.x = sway_pitch
	drone_visual.rotation.z = sway_roll


func _update_ride_platform_rotation() -> void:
	ride_platform.global_rotation = Vector3.ZERO


func _update_idle_hover(delta: float) -> void:
	var hovering: bool = drone_enabled and network_is_idle

	var target_blend: float = 1.0 if hovering else 0.0

	hover_blend = move_toward(
		hover_blend,
		target_blend,
		hover_blend_speed * delta
	)

	if hover_blend > 0.0:
		hover_time += delta * hover_speed
	else:
		hover_time = 0.0

	var vertical_offset: float = (
		sin(hover_time)
		* hover_height
		* hover_blend
	)

	var pitch_offset: float = (
		sin(hover_time * 0.7)
		* deg_to_rad(hover_pitch)
		* hover_blend
	)

	var roll_offset: float = (
		sin(hover_time * 0.9)
		* deg_to_rad(hover_roll)
		* hover_blend
	)

	drone_visual.position = (
		drone_visual_rest_position
		+ Vector3.UP * vertical_offset
	)

	drone_visual.rotation.x = sway_pitch + pitch_offset
	drone_visual.rotation.z = sway_roll + roll_offset


# ============================================================
# PRODUCT COLLECTION
# ============================================================

func _begin_display_collection() -> void:
	_reset_collection_state()

	pickup_interval_timer = beam_activation_time + 0.15

	var display: Node3D = _get_current_display()

	if display == null:
		return

	var order: OrderData = OrderManager.get_order(
		active_order_id
	)

	if order == null:
		return

	if order.state != OrderData.OrderState.ACTIVE:
		return

	var data: ProductData = display.get(
		"product_data"
	) as ProductData

	if data == null:
		return

	for item: OrderItem in order.items:
		if item.product == null:
			continue

		if item.product.resource_path == data.resource_path:
			pickup_remaining = item.quantity
			break

	_calculate_pickup_timing()

	print(
		"ORDER DRONE: Collecting ",
		data.display_name,
		" x",
		pickup_remaining
	)


func _get_current_display() -> Node3D:
	if current_target_index >= route_displays.size():
		return null

	var display: Node3D = route_displays[current_target_index]

	if not is_instance_valid(display):
		return null

	return display


func _calculate_pickup_timing() -> void:
	var quantity: float = float(
		maxi(pickup_remaining, 1)
	)

	pickup_item_duration = pickup_duration / quantity

	pickup_interval_duration = (
		(pickup_duration + pickup_gap) / quantity
	)


func _update_display_collection(delta: float) -> void:
	if pickup_finishing:
		_update_collection_finish(delta)
		return

	pickup_interval_timer -= delta

	if pickup_interval_timer > 0.0:
		return

	# Wait for the previous pickup animation.
	if pickup_product != null:
		return

	if pickup_remaining <= 0:
		_finish_display_collection()
		return

	_collect_one_product()

	pickup_interval_timer = pickup_interval_duration


func _collect_one_product() -> void:
	if not multiplayer.is_server():
		return

	var display: Node3D = _get_current_display()

	if display == null:
		pickup_remaining = 0
		return

	var data: ProductData = display.get(
		"product_data"
	) as ProductData

	if data == null:
		pickup_remaining = 0
		return

	# Reuse server-authoritative inventory logic.
	var taken_product: ProductData = display.ai_take_product()

	if taken_product == null:
		print(
			"ORDER DRONE: Out of stock - ",
			data.display_name
		)

		pickup_remaining = 0
		return

	var product_path: String = taken_product.resource_path

	OrderManager.record_order_stock_taken(
		active_order_id,
		taken_product
	)

	collected_products[product_path] = (
		int(collected_products.get(product_path, 0)) + 1
	)

	pickup_remaining -= 1

	_play_collection_animation(
		display,
		taken_product,
		pickup_item_duration
	)

	print(
		"ORDER DRONE: Picked up ",
		taken_product.display_name,
		" | Remaining: ",
		pickup_remaining,
		" | Shelf stock: ",
		int(display.get("quantity"))
	)


func _finish_display_collection() -> void:
	pickup_finishing = true
	pause_timer = beam_deactivation_time + 0.15

	print(
		"ORDER DRONE: Finished display ",
		current_target_index + 1,
		"/",
		route_displays.size()
	)


func _update_collection_finish(delta: float) -> void:
	pause_timer -= delta

	if pause_timer <= beam_deactivation_time:
		network_beam_active = false

	if pause_timer <= 0.0:
		pickup_finishing = false
		_next_target()


func _reset_collection_state() -> void:
	pickup_remaining = 0
	pickup_interval_timer = 0.0
	pickup_finishing = false
	pause_timer = 0.0


# ============================================================
# PRODUCT PICKUP ANIMATION
# ============================================================

func _play_collection_animation(
	display: Node3D,
	data: ProductData,
	animation_duration: float
) -> void:
	if data.product_mesh == null:
		return

	var product_grid: Node3D = (
		display.get_node_or_null("ProductGrid") as Node3D
	)

	if product_grid == null:
		return

	var mesh_bounds: AABB = data.product_mesh.get_aabb()

	var start_position: Vector3 = product_grid.to_global(
		mesh_bounds.get_center()
	)

	_start_product_pickup.rpc(
		data.resource_path,
		start_position,
		animation_duration
	)


@rpc("authority", "call_local", "reliable")
func _start_product_pickup(
	product_path: String,
	start_world_position: Vector3,
	animation_duration: float
) -> void:
	_finish_product_pickup()

	var data: ProductData = load(product_path) as ProductData

	if data == null or data.product_mesh == null:
		return

	pickup_product = MeshInstance3D.new()
	pickup_product.mesh = data.product_mesh

	pickup_product.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	pickup_product.physics_interpolation_mode = (
		Node.PHYSICS_INTERPOLATION_MODE_OFF
	)

	tractor_beam.add_child(pickup_product)

	pickup_start_position = tractor_beam.to_local(
		start_world_position
	)

	pickup_product.position = pickup_start_position
	pickup_product.rotation = Vector3.ZERO
	pickup_product.scale = Vector3.ONE

	pickup_elapsed = 0.0
	pickup_animation_duration = animation_duration


func _update_product_pickup(delta: float) -> void:
	if pickup_product == null:
		return

	pickup_elapsed += delta

	var progress: float = clampf(
		pickup_elapsed / maxf(pickup_animation_duration, 0.001),
		0.0,
		1.0
	)

	var centered_position: Vector3 = Vector3(
		0.0,
		pickup_start_position.y,
		0.0
	)

	# Stage 1: Move horizontally towards the beam centre.
	if progress < pickup_centering_fraction:
		var center_progress: float = clampf(
			progress / pickup_centering_fraction,
			0.0,
			1.0
		)

		center_progress = smoothstep(
			0.0,
			1.0,
			center_progress
		)

		pickup_product.position = pickup_start_position.lerp(
			centered_position,
			center_progress
		)

	# Stage 2: Lift the product through the beam.
	else:
		var lift_progress: float = clampf(
			(progress - pickup_centering_fraction)
			/ (1.0 - pickup_centering_fraction),
			0.0,
			1.0
		)

		lift_progress = smoothstep(
			0.0,
			1.0,
			lift_progress
		)

		pickup_product.position = centered_position.lerp(
			Vector3.ZERO,
			lift_progress
		)

	pickup_product.rotation.x += (
		pickup_rotation_speed * delta
	)

	var shrink_progress: float = smoothstep(
		0.70,
		1.0,
		progress
	)

	var product_scale: float = lerpf(
		1.0,
		pickup_end_scale,
		shrink_progress
	)

	pickup_product.scale = Vector3.ONE * product_scale

	if progress >= 1.0:
		_finish_product_pickup()


@rpc("authority", "call_local", "reliable")
func _finish_product_pickup() -> void:
	if is_instance_valid(pickup_product):
		pickup_product.queue_free()

	pickup_product = null


# ============================================================
# PRODUCT DELIVERY
# ============================================================

func _begin_delivery() -> void:
	state = DroneState.UNLOADING
	network_beam_active = true

	delivery_grid = (
		get_tree().get_first_node_in_group("online_order_grid")
		as OrderGrid
	)

	delivery_timer = beam_activation_time + 0.15
	delivery_waiting = false

	print(
		"ORDER DRONE: Beginning delivery. Cargo: ",
		collected_products
	)


func _update_delivery(delta: float) -> void:
	if not multiplayer.is_server():
		return

	delivery_timer -= delta

	if delivery_timer > 0.0:
		return

	if delivery_waiting:
		_finish_delivery_product()
		return

	if delivery_grid == null:
		push_warning("ORDER DRONE: Delivery grid missing.")
		_stop_delivery()
		return

	for product_path: String in collected_products.keys():
		if int(collected_products[product_path]) <= 0:
			continue

		_begin_delivery_product(product_path)
		return

	# All cargo successfully unloaded.
	_stop_delivery()


func _begin_delivery_product(product_path: String) -> void:
	var product: ProductData = load(
		product_path
	) as ProductData

	if product == null:
		push_warning("ORDER DRONE: Invalid cargo " + product_path)
		_stop_delivery()
		return

	var placement: Dictionary = (
		delivery_grid.get_next_item_placement(product)
	)

	if placement.is_empty():
		push_warning(
			"ORDER DRONE: No room for " + product.display_name
		)

		_stop_delivery()
		return

	delivery_product_path = product_path
	delivery_waiting = true
	delivery_timer = delivery_duration

	var destination: Transform3D = placement["transform"]

	_start_delivery_visual.rpc(
		product_path,
		destination
	)

	print(
		"ORDER DRONE: Lowering ",
		product.display_name
	)


func _finish_delivery_product() -> void:
	if not multiplayer.is_server():
		return

	var product: ProductData = load(
		delivery_product_path
	) as ProductData

	if product == null or delivery_grid == null:
		_stop_delivery()
		return

	if not delivery_grid.add_drone_product(product):
		push_warning(
			"ORDER DRONE: Placement failed for "
			+ delivery_product_path
		)

		_stop_delivery()
		return

	collected_products[delivery_product_path] = (
		int(collected_products[delivery_product_path]) - 1
	)

	_finish_delivery_visual.rpc()

	delivery_product_path = ""
	delivery_waiting = false
	delivery_timer = delivery_gap


func _stop_delivery() -> void:
	if not multiplayer.is_server():
		return

	_finish_delivery_visual.rpc()

	network_beam_active = false

	print(
		"ORDER DRONE: Unloading finished. Remaining cargo: ",
		collected_products
	)

	if is_instance_valid(delivery_grid):
		delivery_grid.finish_drone_delivery()

	_reset_delivery_state()

	# Allow the tractor beam to retract before returning.
	_return_home(
		maxf(
			return_home_delay,
			beam_deactivation_time
		)
	)


func _reset_delivery_state() -> void:
	delivery_product_path = ""
	delivery_waiting = false
	delivery_grid = null
	delivery_timer = 0.0


# ============================================================
# PRODUCT DELIVERY ANIMATION
# ============================================================

@rpc("authority", "call_local", "reliable")
func _start_delivery_visual(
	product_path: String,
	destination: Transform3D
) -> void:
	_finish_delivery_visual()

	var product: ProductData = load(
		product_path
	) as ProductData

	if product == null or product.product_mesh == null:
		return

	delivery_visual = MeshInstance3D.new()
	delivery_visual.mesh = product.product_mesh

	delivery_visual.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	delivery_visual.physics_interpolation_mode = (
		Node.PHYSICS_INTERPOLATION_MODE_OFF
	)

	# Keep the product independent of the drone's transform.
	get_tree().current_scene.add_child(delivery_visual)

	delivery_end_transform = destination

	var start_position: Vector3 = tractor_beam.global_position

	delivery_start_transform = Transform3D(
		Basis.IDENTITY.scaled(
			Vector3.ONE * delivery_start_scale
		),
		start_position
	)

	delivery_visual.global_transform = delivery_start_transform
	delivery_visual_elapsed = 0.0


func _update_delivery_visual(delta: float) -> void:
	if delivery_visual == null:
		return

	delivery_visual_elapsed += delta

	var progress: float = clampf(
		delivery_visual_elapsed / maxf(delivery_duration, 0.001),
		0.0,
		1.0
	)

	var eased: float = smoothstep(
		0.0,
		1.0,
		progress
	)

	var start_position: Vector3 = (
		delivery_start_transform.origin
	)

	var end_position: Vector3 = (
		delivery_end_transform.origin
	)

	var item_position: Vector3 = start_position.lerp(
		end_position,
		eased
	)

	var start_rotation: Quaternion = (
		delivery_start_transform.basis.get_rotation_quaternion()
	)

	var end_rotation: Quaternion = (
		delivery_end_transform.basis.get_rotation_quaternion()
	)

	var rotation_value: Quaternion = start_rotation.slerp(
		end_rotation,
		eased
	)

	var start_scale: Vector3 = (
		delivery_start_transform.basis.get_scale()
	)

	var end_scale: Vector3 = (
		delivery_end_transform.basis.get_scale()
	)

	var scale_value: Vector3 = start_scale.lerp(
		end_scale,
		eased
	)

	delivery_visual.global_transform = Transform3D(
		Basis(rotation_value).scaled(scale_value),
		item_position
	)


@rpc("authority", "call_local", "reliable")
func _finish_delivery_visual() -> void:
	if is_instance_valid(delivery_visual):
		delivery_visual.queue_free()

	delivery_visual = null


# ============================================================
# TRACTOR BEAM VISUALS
# ============================================================

func _update_tractor_beam(delta: float) -> void:
	var target_extension: float = (
		1.0 if network_beam_active else 0.0
	)

	var duration: float = (
		beam_activation_time
		if network_beam_active
		else beam_deactivation_time
	)

	var step: float = delta / maxf(duration, 0.001)

	beam_extension = move_toward(
		beam_extension,
		target_extension,
		step
	)

	var cutoff: float = 1.0 - beam_extension

	beam_cone.set_instance_shader_parameter(
		"beam_cutoff",
		cutoff
	)

	energy_rings.set_instance_shader_parameter(
		"beam_cutoff",
		cutoff
	)


# ============================================================
# TRACTOR BEAM AUDIO
# ============================================================

func _on_idle_loop_timer_timeout() -> void:
	if drone_enabled:
		idle_loop_audio.play()


func _update_beam_audio(delta: float) -> void:
	if network_beam_active and not beam_audio_started:
		_start_beam_audio()

	if beam_audio_playing:
		_update_beam_audio_crossfade(delta)

		if not beam_normal_audio.playing:
			if not beam_inside_audio.playing:
				beam_audio_playing = false

	if not network_beam_active and not beam_audio_playing:
		beam_audio_started = false


func _start_beam_audio() -> void:
	beam_audio_started = true
	beam_audio_playing = true

	beam_normal_audio.volume_db = 0.0
	beam_inside_audio.volume_db = BEAM_AUDIO_SILENT_DB

	beam_normal_audio.play()
	beam_inside_audio.play()


func _stop_beam_audio() -> void:
	beam_normal_audio.stop()
	beam_inside_audio.stop()

	beam_audio_playing = false
	beam_audio_started = false


func _update_beam_audio_crossfade(delta: float) -> void:
	var normal_target: float = 0.0
	var inside_target: float = BEAM_AUDIO_SILENT_DB

	if not players_in_beam.is_empty():
		normal_target = BEAM_AUDIO_SILENT_DB
		inside_target = 0.0

	beam_normal_audio.volume_db = move_toward(
		beam_normal_audio.volume_db,
		normal_target,
		BEAM_AUDIO_FADE_SPEED * delta
	)

	beam_inside_audio.volume_db = move_toward(
		beam_inside_audio.volume_db,
		inside_target,
		BEAM_AUDIO_FADE_SPEED * delta
	)


# ============================================================
# TRACTOR BEAM DETECTION SIGNALS
# ============================================================

func _is_local_player(body: Node3D) -> bool:
	if not body.is_in_group("player"):
		return false

	return (
		body.get_multiplayer_authority()
		== multiplayer.get_unique_id()
	)


func _on_beam_detection_body_entered(body: Node3D) -> void:
	if not _is_local_player(body):
		return

	if not players_in_beam.has(body):
		players_in_beam.append(body)


func _on_beam_detection_body_exited(body: Node3D) -> void:
	if not _is_local_player(body):
		return

	players_in_beam.erase(body)
