extends Node3D

enum Phase { WAIT, PATROL, SEEK, CHARGE, CARRY, EXIT }

@export_group("Timing")
@export var arrival_delay: float = 15.0
@export var attempt_interval: Vector2 = Vector2(10.0, 18.0)
@export var solo_extra_delay: float = 5.0
@export var immunity: float = 20.0
@export var final_clear_time: float = 10.0
@export_group("Tractor Beam")
@export_range(1.0, 6.0) var radius: float = 3.5
@export_range(0.5, 4.0) var warning_seconds: float = 1.2
@export_range(1.0, 5.0) var carry_seconds: float = 3.0
@export_range(2.0, 7.0) var lift_height: float = 4.5
@export var carry_distance: Vector2 = Vector2(5.0, 8.0)
@export_range(10.0, 15.0) var altitude: float = 12.0
@export_range(1.0, 10.0) var saucer_scale: float = 10.0

const HOME: Vector3 = Vector3(-55, 10, 115)
const SEEK_TIME: float = 2.5

@onready var _ship: Node3D = $Ship
@onready var _beam: Node3D = $Ship/Beam
@onready var _warning: MeshInstance3D = $Warning
@onready var _players: Node = $"../Players"
@onready var _ice: Node = $"../IceController"

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _phase: Phase = Phase.WAIT
var _target: int = 0
var _origin: Vector3
var _goal: Vector3
var _started: float
var _duration: float
var _next_attempt: float
var _immune_until: Dictionary[int, float] = {}
var _captive: CharacterBody3D
var _pickup: Vector3
var _yaw: float
var _input_was_locked: bool


func _ready() -> void:
	process_physics_priority = 110 # After the rink's movement controller.
	$Ship/Saucer.scale = Vector3.ONE * saucer_scale
	_warning.scale = Vector3(radius, 1.0, radius)
	stop_round()


func start_round() -> void:
	stop_round()
	_immune_until.clear()
	_started = NetworkClock.get_time()
	_ship.position = HOME
	_ship.reset_physics_interpolation()
	set_physics_process(true)


func stop_round() -> void:
	_release()
	set_physics_process(false)
	_phase = Phase.WAIT
	_ship.hide()
	_warning.hide()
	_beam.hide()
	$Ship/Hum.stop()
	$Ship/BeamSound.stop()


func _exit_tree() -> void:
	_release()


func is_local_captive() -> bool:
	return is_instance_valid(_captive)


func _player(id: int) -> CharacterBody3D:
	return _players.get_node_or_null(str(id)) as CharacterBody3D


func _physics_process(_delta: float) -> void:
	var now: float = NetworkClock.get_time()
	if multiplayer.is_server():
		_direct(now)
	if _phase == Phase.WAIT:
		return
	if _phase == Phase.EXIT and now >= _started + _duration:
		stop_round()
		return

	var t: float = clampf((now - _started) / _duration, 0.0, 1.0)
	var eased: float = smoothstep(0.0, 1.0, t)
	var destination: Vector3 = _goal
	if _phase == Phase.SEEK:
		var tracked: CharacterBody3D = _player(_target)
		if tracked != null:
			destination = tracked.global_position.slide(Vector3.UP)
	if _phase == Phase.CARRY:
		eased = smoothstep(0.28, 0.96, t)
	_ship.position = _origin.lerp(destination + Vector3.UP * altitude, eased)
	if _phase == Phase.EXIT:
		_ship.position = _origin.lerp(HOME, eased)
	if _phase == Phase.PATROL or _phase == Phase.EXIT:
		_ship.position.y += sin(t * PI) * 9.0
	_ship.position.y += sin(now * 2.3) * 0.18 * eased
	$Ship/Saucer.rotation.y = fmod(now * 0.55, TAU)

	if _phase == Phase.CHARGE or _phase == Phase.CARRY:
		_beam.scale = Vector3(radius * 2.0, _ship.position.y * 0.5, radius * 2.0)
	if _phase == Phase.CHARGE:
		$Warning/Countdown.scale = Vector3.ONE * maxf(0.02, 1.0 - t)
		_set_cutoff(1.0 - t)
	elif _phase == Phase.CARRY and is_local_captive():
		_lift(t)


# Only the host chooses targets, adjudicates dodges and picks landing points.
func _direct(now: float) -> void:
	var left: float = get_parent().get("_round_time_remaining")
	if _phase == Phase.EXIT:
		return
	if left <= final_clear_time:
		if _phase != Phase.WAIT:
			_change(Phase.EXIT, 0, HOME, 4.0)
		return
	if _phase == Phase.WAIT:
		if now >= _started + arrival_delay:
			_next_attempt = now + 5.0
			_patrol(now)
		return
	if _target != 0 and _player(_target) == null:
		_patrol(now)
		return
	if now < _started + _duration:
		return

	match _phase:
		Phase.PATROL:
			var candidates: Array[int] = []
			for child: Node in _players.get_children():
				var avatar: CharacterBody3D = child as CharacterBody3D
				if avatar == null or not avatar.name.is_valid_int():
					continue
				var id: int = int(avatar.name)
				if now >= _immune_until.get(id, 0.0) and _over_ice(avatar.global_position):
					candidates.append(id)
			var required: float = final_clear_time + SEEK_TIME + warning_seconds + carry_seconds + 1.0
			if candidates.is_empty() or left <= required:
				_next_attempt = now + (left - final_clear_time if left <= required else 4.0)
				_patrol(now)
				return
			_next_attempt = now + _rng.randf_range(attempt_interval.x, attempt_interval.y)
			if _players.get_child_count() == 1:
				_next_attempt += solo_extra_delay
			var chosen: int = candidates[_rng.randi_range(0, candidates.size() - 1)]
			_change(Phase.SEEK, chosen, _player(chosen).global_position.slide(Vector3.UP), SEEK_TIME)
		Phase.SEEK:
			var point: Vector3 = _player(_target).global_position
			if _over_ice(point):
				_change(Phase.CHARGE, _target, point.slide(Vector3.UP), warning_seconds)
			else:
				_patrol(now)
		Phase.CHARGE:
			var feet: Vector3 = _player(_target).global_position
			var flat: Vector3 = feet.slide(Vector3.UP)
			if flat.distance_to(_goal) <= radius and _over_ice(feet):
				for attempt: int in 16:
					var direction: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
					var landing: Vector3 = flat + direction * _rng.randf_range(carry_distance.x, carry_distance.y)
					if absf(landing.x) < 27.0 and absf(landing.z) < 27.0 and _over_ice(landing, true):
						_immune_until[_target] = now + carry_seconds + immunity
						_change(Phase.CARRY, _target, landing, carry_seconds)
						return
			_patrol(now)
		Phase.CARRY:
			_patrol(now)


func _over_ice(point: Vector3, landing: bool = false) -> bool:
	if point.y < -0.3 or point.y > lift_height:
		return false
	var flat: Vector3 = point.slide(Vector3.UP)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		flat + Vector3.UP * (lift_height if landing else 0.1), flat - Vector3.UP * 0.2, 3 if landing else 1
	)
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == $"../Ground"


func _patrol(now: float) -> void:
	var waypoint: Vector3 = Vector3(_rng.randf_range(-23, 23), 0, _rng.randf_range(-23, 23))
	_change(Phase.PATROL, 0, waypoint, maxf(1.0, _next_attempt - now))


func _change(next: Phase, id: int, goal: Vector3, seconds: float) -> void:
	_sync_phase.rpc(next, id, _ship.position, goal, seconds, NetworkClock.get_time())


@rpc("authority", "call_local", "reliable")
func _sync_phase(next: Phase, id: int, origin: Vector3, goal: Vector3,
		seconds: float, started: float) -> void:
	_release()
	_phase = next
	_target = id
	_origin = origin
	_goal = goal
	_started = started
	_duration = seconds
	_ship.show()
	_warning.visible = next == Phase.CHARGE
	_beam.visible = next == Phase.CHARGE or next == Phase.CARRY
	if not $Ship/Hum.playing:
		$Ship/Hum.play()
	if next == Phase.CHARGE:
		_warning.position = goal + Vector3.UP * 0.045
		_set_cutoff(1.0)
		$Ship/BeamSound.play()
	elif next == Phase.CARRY:
		_set_cutoff(0.0)
		if id == multiplayer.get_unique_id():
			_capture()
	else:
		$Ship/BeamSound.stop()


func _set_cutoff(value: float) -> void:
	$Ship/Beam/BeamCone.set_instance_shader_parameter("beam_cutoff", value)
	$Ship/Beam/EnergyRings.set_instance_shader_parameter("beam_cutoff", value)


func _capture() -> void:
	_captive = _player(_target)
	if not is_local_captive():
		return
	_pickup = _captive.global_position
	_yaw = _captive.get_node("Armature").global_rotation.y
	_input_was_locked = _captive.get("tutorial_input_locked")
	if _captive.get("attached_cart") != null:
		_captive.call("try_release_cart")
	_captive.call("set_tutorial_input_locked", true)
	_captive.set("movement_locked", true)
	_ice.call("reset_ice_momentum")


func _lift(t: float) -> void:
	var lift: float = smoothstep(0.0, 0.28, t)
	var overhead: Vector3 = _ship.position.slide(Vector3.UP) + Vector3.UP * lift_height
	_captive.global_position = _pickup.lerp(overhead, lift)
	_captive.velocity = Vector3.ZERO
	var facing: float = _yaw + TAU * smoothstep(0.0, 1.0, t)
	_captive.get_node("Armature").global_rotation.y = facing
	_captive.set("network_rotation_y", facing)
	_captive.call("_update_network_movement_state")


func _release() -> void:
	if not is_local_captive():
		return
	_captive.velocity = Vector3.ZERO
	_captive.call("set_tutorial_input_locked", _input_was_locked)
	_captive.set("movement_locked", not get_parent().get("game_started"))
	_captive = null
