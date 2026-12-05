
extends AnimatableBody3D
class_name ConveyorObstacle


@export var movement_enabled: bool = true

@export_group("Spawn Effects")
@export var fade_in_duration: float = 0.75

@export_group("Rolling Speed")
@export var rolling_speed: float = 6.0
@export var rolling_movement_multiplier: float = 3.0

@export_group("Rolling Bounce")
@export var bounce_enabled: bool = true
@export var bounce_height: float = 1.5
@export var bounce_interval: float = 1.2

@export_group("Player Knockback")
@export var knockback_strength: float = 12.0
@export var knockback_upward: float = 5.0
@export var knockback_cooldown: float = 0.8

var conveyor_belt: ConveyorBelt = null
var is_rolling: bool = false
var spawn_time: float = 0.0
var initial_position: Vector3 = Vector3.ZERO
var initial_rolling_rotation: Quaternion = Quaternion.IDENTITY
var _last_hit_times: Dictionary = {}



func configure_product(product: ProductData, scale_multiplier: float = 10.0) -> void:
	if product == null or product.product_mesh == null:
		push_warning("CONVEYOR: Product has no mesh.")
		return

	var mesh_instance: MeshInstance3D = $RollingPivot/MeshInstance3D
	var collision: CollisionShape3D = $CollisionShape3D

	var mesh: Mesh = product.product_mesh
	var bounds: AABB = mesh.get_aabb()

	if bounds.size.y <= 0.0:
		return

	var scale_factor: float = scale_multiplier
	var scaled_size: Vector3 = bounds.size * scale_factor

	# Use the existing mesh, but scale and center it.
	mesh_instance.mesh = mesh
	mesh_instance.scale = Vector3.ONE * scale_factor
	mesh_instance.position = Vector3(
		-bounds.get_center().x * scale_factor,
		-bounds.position.y * scale_factor,
		-bounds.get_center().z * scale_factor
	)
	
	if is_rolling:
		$RollingPivot.position.y = scaled_size.y * 0.5
		mesh_instance.position.y -= scaled_size.y * 0.5
		
	# Each obstacle gets its own collision shape.
	if is_rolling:
		var sphere_shape: SphereShape3D = SphereShape3D.new()
		sphere_shape.radius = maxf(
			scaled_size.x,
			maxf(scaled_size.y, scaled_size.z)
		) * 0.5

		collision.shape = sphere_shape
	else:
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = scaled_size

		collision.shape = box_shape

	collision.position = Vector3(0.0, scaled_size.y * 0.5, 0.0)


func _ready() -> void:
	initial_position = position
	initial_rolling_rotation = $RollingPivot.quaternion

	if fade_in_duration > 0.0:
		$RollingPivot/MeshInstance3D.transparency = 1.0


func _physics_process(_delta: float) -> void:
	if not movement_enabled:
		return

	if not is_instance_valid(conveyor_belt):
		return

	# Wait until the client has a valid host-time estimate.
	if not NetworkClock.has_valid_time():
		return

	var elapsed: float = maxf(
		0.0,
		NetworkClock.get_time() - spawn_time
	)
	
	# Fade in based on elapsed network time.
	if fade_in_duration > 0.0:
		$RollingPivot/MeshInstance3D.transparency = 1.0 - clampf(
			elapsed / fade_in_duration,
			0.0,
			1.0
		)

	var belt_velocity: Vector3 = conveyor_belt.get_belt_velocity()

	var movement_multiplier: float = 1.0

	if is_rolling:
		movement_multiplier = rolling_movement_multiplier

	# Convert world-space belt movement into parent-local space.
	var local_velocity: Vector3 = (
		get_parent_node_3d().global_basis.inverse()
		* belt_velocity
	)

	var new_position: Vector3 = (
		initial_position
		+ local_velocity * movement_multiplier * elapsed
	)

	# Deterministic bounce, based on elapsed network time.
	if is_rolling and bounce_enabled and bounce_interval > 0.0:
		var progress: float = fposmod(
			elapsed,
			bounce_interval
		) / bounce_interval

		var height_offset: float = (
			4.0
			* bounce_height
			* progress
			* (1.0 - progress)
		)

		new_position.y += height_offset

	position = new_position

	# Deterministic rolling animation.
	if is_rolling and belt_velocity.length_squared() > 0.0001:
		var belt_direction: Vector3 = belt_velocity.normalized()

		var world_roll_axis: Vector3 = (
			Vector3.UP.cross(belt_direction).normalized()
		)

		var local_roll_axis: Vector3 = (
			global_basis.inverse() * world_roll_axis
		).normalized()

		var roll_rotation: Quaternion = Quaternion(
			local_roll_axis,
			rolling_speed * elapsed
		)

		$RollingPivot.quaternion = (
			initial_rolling_rotation * roll_rotation
		).normalized()

	# Only the host determines obstacle hits.
	if multiplayer.is_server():
		_check_player_collisions()


func _check_player_collisions() -> void:
	if not multiplayer.is_server():
		return

	if not is_rolling:
		return

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = $CollisionShape3D.shape
	query.transform = $CollisionShape3D.global_transform
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]

	var results: Array[Dictionary] = space_state.intersect_shape(query, 16)
	var now: float = Time.get_ticks_msec() / 1000.0

	for result: Dictionary in results:
		var player: CharacterBody3D = result["collider"] as CharacterBody3D

		if player == null:
			continue

		if not player.has_method("receive_conveyor_knockback"):
			continue

		var peer_id: int = player.get_multiplayer_authority()
		var last_hit: float = _last_hit_times.get(peer_id, -100.0)

		if now - last_hit < knockback_cooldown:
			continue

		_last_hit_times[peer_id] = now

		var direction: Vector3 = player.global_position - global_position
		direction.y = 0.0

		if direction.length_squared() < 0.001:
			direction = conveyor_belt.get_belt_velocity()

		direction = direction.normalized()

		var impulse: Vector3 = (
			direction * knockback_strength
			+ Vector3.UP * knockback_upward
		)

		if peer_id == 1:
			player.receive_conveyor_knockback(impulse)
		else:
			player.apply_conveyor_knockback.rpc_id(peer_id, impulse)
