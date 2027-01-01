extends "res://scripts/carts/push_cart.gd"

## BasketCart only. Keep the thrower's capsule and CartPusher clear during
## the handoff. The floor, rings, other players and other carts stay active.
const RELEASE_GRACE: float = 0.40

var _thrower: CharacterBody3D
var _release_after_grab: bool = false
var _grace_left: float = 0.0


func grab_cart(player_node: CharacterBody3D) -> void:
	if not _request_pending:
		_release_after_grab = false
	super.grab_cart(player_node)


func release_cart() -> void:
	if _request_pending:
		# The player clears attached_cart even if the grab reply is in flight.
		_release_after_grab = player_character != null
		return
	if multiplayer.is_server():
		super.release_cart()
		return
	if not is_multiplayer_authority() or player_character == null:
		return

	_ignore_thrower(player_character)
	player_character = null
	_request_pending = true
	# Predict free flight immediately. Send the last frame with the reliable
	# release instead of relying on the last synchronizer packet arriving.
	gravity_scale = 1.0
	cart_synchronizer.set_multiplayer_authority(1)
	_release_from_client.rpc_id(1, _authority_sequence, global_transform,
			linear_velocity, angular_velocity)


@rpc("any_peer", "call_remote", "reliable")
func _release_from_client(sequence: int, pose: Transform3D,
		speed: Vector3, spin: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != _cart_owner_id or sequence != _authority_sequence:
		_reject_cart_request(sender)
		return

	# For an invalid snapshot, release from the last replicated state.
	if (pose.is_finite() and speed.is_finite() and spin.is_finite()
			and pose.origin.distance_squared_to(global_position) <= 25.0
			and pose.basis.determinant() > 0.9 and pose.basis.determinant() < 1.1
			and speed.length_squared() <= 40.0 * 40.0 and spin.length_squared() <= 100.0 * 100.0):
		global_transform = pose.orthonormalized()
		linear_velocity = speed
		angular_velocity = spin
		sleeping = false

	# The inherited host path validates the RPC sender, records scoring credit
	# and broadcasts the authority sequence to everyone.
	request_cart_authority(false)


func _apply_cart_authority(peer_id: int, state: bool) -> void:
	var previous_owner: int = get_multiplayer_authority()
	super._apply_cart_authority(peer_id, state)
	if state:
		_restore_collisions()
		if _release_after_grab and is_multiplayer_authority() and player_character != null:
			_release_after_grab = false
			release_cart.call_deferred()
	else:
		var avatar: CharacterBody3D = get_node_or_null("../Players/%d" % previous_owner) as CharacterBody3D
		if avatar != null:
			_ignore_thrower(avatar)


func _ignore_thrower(avatar: CharacterBody3D) -> void:
	if _thrower != avatar:
		_restore_collisions()
		_thrower = avatar
		add_collision_exception_with(avatar)
		var pusher: PhysicsBody3D = avatar.get_node_or_null("CartPusher") as PhysicsBody3D
		if pusher != null:
			add_collision_exception_with(pusher)
	_grace_left = RELEASE_GRACE


func _restore_collisions() -> void:
	if is_instance_valid(_thrower):
		remove_collision_exception_with(_thrower)
		var pusher: PhysicsBody3D = _thrower.get_node_or_null("CartPusher") as PhysicsBody3D
		if pusher != null:
			remove_collision_exception_with(pusher)
	_thrower = null
	_grace_left = 0.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_instance_valid(_thrower):
		return
	_grace_left -= delta
	if _grace_left > 0.0:
		return
	# Re-enabling contact mid-jump while the capsule still overlaps the
	# handle can launch the player. Allow a little extra time to clear it.
	if _grace_left > -0.8:
		var offset: Vector3 = _thrower.global_position - global_position
		if offset.slide(Vector3.UP).length_squared() < 1.6 * 1.6:
			return
	_restore_collisions()
