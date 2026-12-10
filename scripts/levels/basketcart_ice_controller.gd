
extends Node

## Horizontal ice movement controller for Basketcart.
## Attach this script to the IceController child node.

@export_group("Node References")
@export var players_path: NodePath = ^"../Players"

@export_group("Ice Movement")
@export var max_speed_multiplier: float = 1.35
@export var ground_acceleration: float = 9.0
@export var turn_acceleration: float = 4.5
@export var air_steering: float = 2.0
@export var ground_friction: float = 2.0
@export var air_friction: float = 0.15

@export_group("Speed Tuning")
@export var walk_speed_multiplier: float = 1.0
@export var sprint_speed_multiplier: float = 1.0

@export_group("Animation")
@export var coasting_fade_speed: float = 3.0
@export var movement_fade_speed: float = 5.0
@export var footstep_stop_threshold: float = 0.08

@export_group("Cart Interaction")
@export var cart_interaction_distance: float = 2.0

var players: Node = null
var ice_velocity: Vector3 = Vector3.ZERO
var controlled_player: CharacterBody3D = null

var animation_blend: float = 1.0
var _left_mouse_was_pressed: bool = false
var _was_holding_cart: bool = false


func _ready() -> void:
	process_physics_priority = 100

	players = get_node_or_null(players_path)

	if players == null:
		push_error(
			"BasketcartIceController: Players node not found at "
			+ str(players_path)
		)


func _physics_process(delta: float) -> void:
	var left_mouse_pressed: bool = Input.is_mouse_button_pressed(
		MOUSE_BUTTON_LEFT
	)

	var left_mouse_just_pressed: bool = (
		left_mouse_pressed
		and not _left_mouse_was_pressed
	)

	_left_mouse_was_pressed = left_mouse_pressed

	if players == null:
		return

	var player: CharacterBody3D = _get_local_player()

	if player == null:
		ice_velocity = Vector3.ZERO
		controlled_player = null
		animation_blend = 1.0
		_was_holding_cart = false
		return

	if controlled_player != player:
		controlled_player = player
		ice_velocity = Vector3.ZERO
		animation_blend = 1.0
		_was_holding_cart = false

	player.set("block_movement_until_keys_released", true)

	# Detect a release before processing any new cart interaction.
	var cart_released_this_frame: bool = (
		_handle_cart_perspective(player)
	)

	if player.get("movement_locked"):
		ice_velocity = Vector3.ZERO
		return

	if not player.call("can_process_gameplay_input"):
		ice_velocity = Vector3.ZERO
		return

	_handle_cart_interaction(
		player,
		left_mouse_just_pressed,
		cart_released_this_frame
	)

	# Check again in case this frame grabbed a cart.
	_handle_cart_perspective(player)

	_apply_ice_movement(player, delta)


func _get_local_player() -> CharacterBody3D:
	var local_peer_id: int = multiplayer.get_unique_id()

	return players.get_node_or_null(
		str(local_peer_id)
	) as CharacterBody3D


func _handle_cart_perspective(
	player: CharacterBody3D
) -> bool:
	var current_cart: Variant = player.get("attached_cart")
	var is_holding_cart: bool = current_cart != null

	# Detect the transition from holding a cart to releasing it.
	var cart_was_released: bool = (
		_was_holding_cart and not is_holding_cart
	)

	if cart_was_released:
		_force_third_person(player)

	_was_holding_cart = is_holding_cart

	return cart_was_released


func _force_third_person(player: CharacterBody3D) -> void:
	var camera_tween: Tween = player.get("camera_fade_tween")
	if camera_tween != null and camera_tween.is_valid():
		camera_tween.kill()

	if is_instance_valid(TransitionManager.fade_rect):
		var fade_color: Color = TransitionManager.fade_rect.modulate
		fade_color.a = 0.0
		TransitionManager.fade_rect.modulate = fade_color


func _handle_cart_interaction(
	player: CharacterBody3D,
	left_mouse_just_pressed: bool,
	cart_released_this_frame: bool
) -> void:
	# The player's normal input handler may have just released the cart.
	# Do not let this same input trigger an immediate pickup.
	if cart_released_this_frame:
		return

	var interact_pressed: bool = (
		Input.is_action_just_pressed("interact")
		or left_mouse_just_pressed
	)

	if not interact_pressed:
		return

	if player.get("attached_cart") != null:
		return

	if not player.is_on_floor():
		return

	if not player.call("can_pickup_equipment"):
		return

	var nearby_cart: RigidBody3D = _find_nearby_cart(player)

	if nearby_cart == null:
		return

	# Switch to third person immediately if necessary.
	if player.get("network_first_person"):
		player.call("_set_perspective", false)

	# Reuse the existing cart attachment and IK system.
	player.call("interact_with_item", nearby_cart)

	# Cancel the normal grab camera transition.
	if player.get("attached_cart") == nearby_cart:
		_cancel_cart_grab_camera_fade(player)

	_was_holding_cart = player.get("attached_cart") != null


func _cancel_cart_grab_camera_fade(
	player: CharacterBody3D
) -> void:
	var camera_tween: Tween = player.get("camera_fade_tween")

	if camera_tween != null and camera_tween.is_valid():
		camera_tween.kill()

	if is_instance_valid(TransitionManager.fade_rect):
		var fade_color: Color = (
			TransitionManager.fade_rect.modulate
		)

		fade_color.a = 0.0
		TransitionManager.fade_rect.modulate = fade_color


func _find_nearby_cart(
	player: CharacterBody3D
) -> RigidBody3D:
	var scene_root: Node = get_tree().current_scene

	if scene_root == null:
		return null

	var rigid_bodies: Array[Node] = scene_root.find_children(
		"*",
		"RigidBody3D",
		true,
		false
	)

	var closest_cart: RigidBody3D = null
	var closest_distance: float = cart_interaction_distance

	for node in rigid_bodies:
		var cart: RigidBody3D = node as RigidBody3D

		if cart == null:
			continue

		if not cart.has_method("is_cart"):
			continue

		if not cart.call("is_cart"):
			continue

		if not cart.has_method("grab_cart"):
			continue

		if cart.get("player_character") != null:
			continue

		var distance: float = player.global_position.distance_to(
			cart.global_position
		)

		if distance < closest_distance:
			closest_distance = distance
			closest_cart = cart

	return closest_cart


func _apply_ice_movement(
	player: CharacterBody3D,
	delta: float
) -> void:
	var raw_input: Vector2 = Input.get_vector(
		"left",
		"right",
		"up",
		"down"
	)

	var move_direction: Vector3 = player.call(
		"_get_movement_direction",
		raw_input
	)

	move_direction.y = 0.0
	move_direction = move_direction.normalized()

	var grounded: bool = player.is_on_floor()
	var crouching: bool = player.get("is_crouching")

	var has_directional_input: bool = (
		raw_input.length_squared() > 0.001
	)

	var sprinting: bool = (
		Input.is_action_pressed("sprint")
		and not crouching
		and has_directional_input
	)

	player.set("is_sprinting", sprinting)

	var base_speed: float = (
		player.get("sprint_speed")
		if sprinting
		else player.get("walk_speed")
	)

	var speed_multiplier: float = (
		sprint_speed_multiplier
		if sprinting
		else walk_speed_multiplier
	)

	var maximum_speed: float = (
		base_speed
		* speed_multiplier
		* max_speed_multiplier
	)

	if has_directional_input:
		var target_velocity: Vector3 = (
			move_direction * maximum_speed
		)

		var acceleration_amount: float

		if not grounded:
			acceleration_amount = air_steering
		elif ice_velocity.length_squared() < 0.05:
			acceleration_amount = ground_acceleration
		else:
			var direction_alignment: float = (
				ice_velocity.normalized().dot(move_direction)
			)

			if direction_alignment > 0.75:
				acceleration_amount = ground_acceleration
			else:
				acceleration_amount = turn_acceleration

		ice_velocity = ice_velocity.move_toward(
			target_velocity,
			acceleration_amount * delta
		)
	else:
		var friction_amount: float = (
			ground_friction
			if grounded
			else air_friction
		)

		ice_velocity = ice_velocity.move_toward(
			Vector3.ZERO,
			friction_amount * delta
		)

	ice_velocity.y = 0.0

	if ice_velocity.length() > maximum_speed and maximum_speed > 0.0:
		ice_velocity = ice_velocity.normalized() * maximum_speed

	var vertical_velocity: float = player.velocity.y

	player.velocity = ice_velocity
	player.velocity.y = 0.0

	player.move_and_slide()

	player.velocity.y = vertical_velocity

	ice_velocity = Vector3(
		player.velocity.x,
		0.0,
		player.velocity.z
	)

	player.call("_update_movement_animation")

	_update_coasting_animation(
		player,
		grounded,
		has_directional_input,
		delta
	)

	player.call(
		"_update_character_rotation",
		raw_input,
		move_direction,
		delta
	)

	player.call("_update_network_movement_state")


func _update_coasting_animation(
	player: CharacterBody3D,
	grounded: bool,
	has_directional_input: bool,
	delta: float
) -> void:
	var target_blend: float = 1.0

	if grounded and not has_directional_input:
		target_blend = 0.0

	var fade_speed: float = (
		movement_fade_speed
		if target_blend > animation_blend
		else coasting_fade_speed
	)

	animation_blend = move_toward(
		animation_blend,
		target_blend,
		fade_speed * delta
	)

	var normal_blend: float = player.get("network_anim_blend")

	var blended_animation: float = (
		normal_blend * animation_blend
	)

	player.set("network_anim_blend", blended_animation)
	player.set("_smoothed_sprint_blend", blended_animation)
	player.set("_smoothed_crouch_blend", blended_animation)

	var anim_tree: AnimationTree = player.get("anim_tree")

	if anim_tree != null:
		anim_tree.set(
			"parameters/MovementState/BlendSpace1D/blend_position",
			blended_animation
		)

		anim_tree.set(
			"parameters/CrouchingState/BlendSpace1D/blend_position",
			blended_animation
		)

	_set_footsteps_paused(
		player,
		animation_blend <= footstep_stop_threshold
	)


func _set_footsteps_paused(
	player: CharacterBody3D,
	paused: bool
) -> void:
	var footstep_player: AudioStreamPlayer3D = (
		player.get("footstep_player")
	)

	if footstep_player != null:
		footstep_player.stream_paused = paused


func reset_ice_momentum() -> void:
	ice_velocity = Vector3.ZERO
	animation_blend = 1.0
	_was_holding_cart = false
