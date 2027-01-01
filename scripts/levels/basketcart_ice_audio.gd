extends Node3D

const GLIDE: AudioStream = preload("res://assets/sounds/basketcart/ice_glide.wav")
const WHEELS: AudioStream = preload("res://assets/sounds/basketcart/cart_on_ice.wav")
const SKID: AudioStream = preload("res://assets/sounds/basketcart/ice_skid.wav")
const LAND: AudioStream = preload("res://assets/sounds/basketcart/cart_ice_land.wav")
const CRACK: AudioStream = preload("res://assets/sounds/basketcart/ice_crack.wav")

@export_range(-60, 0) var glide_db: float = -15.0
@export_range(-60, 0) var wheels_db: float = -17.0
@export_range(-60, 0) var skid_db: float = -15.0
@export_range(-60, 0) var landing_db: float = -13.0
@export_range(-60, 0) var crack_db: float = -24.0
@export var crack_interval: Vector2 = Vector2(13, 23)

@onready var _ground: StaticBody3D = $"../Ground"
@onready var _players: Node = $"../Players"
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _loops: Dictionary[Node3D, AudioStreamPlayer3D] = {}
var _carts: Array[RigidBody3D] = []
var _fall_speed: Dictionary[RigidBody3D, float] = {}
var _landing_delay: Dictionary[RigidBody3D, float] = {}
var _skid_delay: float = 0.0
var _next_crack: float = 0.0


func _ready() -> void:
	process_physics_priority = 120
	set_physics_process(false)


func start_round() -> void:
	stop_round()
	for body: Node in get_parent().call("_get_carts"):
		var cart: RigidBody3D = body as RigidBody3D
		if cart != null:
			cart.max_contacts_reported = 8
			cart.contact_monitor = true
			_carts.append(cart)
	_next_crack = _rng.randf_range(6.0, 12.0)
	_skid_delay = 0.0
	set_physics_process(true)


func stop_round() -> void:
	set_physics_process(false)
	for child: Node in get_children():
		child.queue_free()
	_loops.clear()
	_carts.clear()
	_fall_speed.clear()
	_landing_delay.clear()


func _physics_process(delta: float) -> void:
	_skid_delay -= delta
	_next_crack -= delta
	if _next_crack <= 0.0:
		_next_crack = _rng.randf_range(crack_interval.x, crack_interval.y)
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			var offset: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0, TAU)) * 14.0
			var point: Vector3 = (camera.global_position + offset).clamp(Vector3(-24, 0, -24), Vector3(24, 0, 24))
			_play_once(CRACK, point, crack_db, 60.0)

	for child: Node in _players.get_children():
		var avatar: CharacterBody3D = child as CharacterBody3D
		if avatar == null:
			continue
		var local: bool = avatar.is_multiplayer_authority()
		var motion: Vector3 = avatar.velocity if local else avatar.get("network_velocity")
		var speed: float = motion.slide(Vector3.UP).length()
		if speed > 0.25 and _on_ice(avatar):
			_roll(avatar, GLIDE, speed, glide_db if local else glide_db - 7.0, delta)
		else:
			_roll(avatar, GLIDE, 0.0, glide_db, delta)

	for cart: RigidBody3D in _carts:
		if is_instance_valid(cart):
			_update_cart(cart, delta)


func _on_ice(body: PhysicsBody3D) -> bool:
	# Remote avatars interpolate without local floor contacts.
	var feet: Vector3 = body.global_position
	if absf(feet.y) > 0.14:
		return false
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * 0.16, feet - Vector3.UP * 0.16, 1, [body.get_rid()]
	)
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == _ground


func _update_cart(cart: RigidBody3D, delta: float) -> void:
	var pushed: bool = cart.get("is_being_pushed")
	var contacts: Array[Node3D] = cart.get_colliding_bodies()
	var touching: bool = _ground in contacts
	var rolling: bool = touching or (pushed and _on_ice(cart))
	var speed: float = cart.linear_velocity.slide(Vector3.UP).length()
	_roll(cart, WHEELS, speed if rolling else 0.0, wheels_db, delta)

	# Use the fastest descent before contact, not the velocity after a bounce.
	var delay: float = _landing_delay.get(cart, 0.0) - delta
	var fall: float = _fall_speed.get(cart, 0.0)
	if pushed or cart.get("last_release_peer_id") == 0:
		fall = 0.0
	elif touching:
		if fall >= 2.4 and delay <= 0.0:
			_play_once(LAND, cart.global_position, landing_db - clampf(8.0 - fall, 0.0, 6.0))
			delay = 0.85
		fall = 0.0
	elif not contacts.is_empty() or cart.linear_velocity.y >= 0.0:
		fall = 0.0
	else:
		fall = maxf(fall, -cart.linear_velocity.y)
	_fall_speed[cart] = fall
	_landing_delay[cart] = delay


func skid(player: CharacterBody3D) -> void:
	if is_physics_processing() and _skid_delay <= 0.0 and _on_ice(player):
		_play_once(SKID, player.global_position, skid_db)
		_skid_delay = 0.9


func _voice(stream: AudioStream, distance: float = 32.0) -> AudioStreamPlayer3D:
	var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	voice.bus = &"SFX"
	voice.stream = stream
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.max_distance = distance
	add_child(voice)
	return voice


func _play_once(stream: AudioStream, point: Vector3, db: float, distance: float = 32.0) -> void:
	var voice: AudioStreamPlayer3D = _voice(stream, distance)
	voice.global_position = point
	voice.volume_db = db
	voice.pitch_scale = _rng.randf_range(0.91, 1.07)
	voice.finished.connect(voice.queue_free)
	voice.play()


func _roll(body: Node3D, stream: AudioStream, speed: float, db: float, delta: float) -> void:
	var voice: AudioStreamPlayer3D = _loops.get(body)
	var strength: float = smoothstep(0.25, 7.0, speed)
	if voice == null:
		if strength < 0.005:
			return
		voice = _voice(stream)
		voice.volume_db = -80.0
		_loops[body] = voice
		if not body.tree_exiting.is_connected(_forget.bind(body)):
			body.tree_exiting.connect(_forget.bind(body), CONNECT_ONE_SHOT)
	voice.global_position = body.global_position
	if not voice.playing:
		if strength < 0.005:
			return
		voice.play(_rng.randf_range(0.0, stream.get_length() * 0.95))
	var gain: float = lerpf(voice.volume_linear, db_to_linear(db) * strength, 1.0 - exp(-22.0 * delta))
	voice.volume_linear = gain
	voice.pitch_scale = lerpf(0.78, 1.1, strength)
	if strength < 0.005 and gain < 0.001:
		voice.stop()


func _forget(body: Node3D) -> void:
	if _loops.has(body):
		_loops[body].queue_free()
		_loops.erase(body)
