extends Node3D

signal player_impact(player: CharacterBody3D)


@export_group("Electrical Hum")
@export_range(-80.0, 6.0, 0.5) var hum_min_volume: float = -45.0
@export_range(-80.0, 6.0, 0.5) var hum_max_volume: float = -10.0
@export_range(0.1, 2.0, 0.01) var hum_min_pitch: float = 0.75
@export_range(0.1, 2.0, 0.01) var hum_max_pitch: float = 1.15

@export_group("Impact Sound")
@export_range(-80.0, 6.0, 0.5) var impact_volume: float = -4.0

@export_group("Shutdown Sound")
@export_range(-80.0, 6.0, 0.5) var shutdown_volume: float = -3.0

@onready var hum_player: AudioStreamPlayer3D = $ElectricalHumPlayer
@onready var impact_player: AudioStreamPlayer3D = $ImpactSoundPlayer
@onready var shutdown_player: AudioStreamPlayer3D = $ShutdownSoundPlayer

@onready var surface: MeshInstance3D = $StaticBody3D/MeshInstance3D
@onready var barrier: StaticBody3D = $StaticBody3D

var _player: CharacterBody3D
var _strength: float = 0.0
var _age: float = 1.0
var _armed: bool = true


func _ready() -> void:
	surface.hide()
	$Area3D.body_entered.connect(_on_body_entered)
	$Area3D.body_exited.connect(_on_body_exited)


func _update_hum() -> void:
	if _strength <= 0.0:
		if hum_player.playing:
			hum_player.stop()
		return

	hum_player.volume_db = lerpf(
		hum_min_volume,
		hum_max_volume,
		_strength
	)

	hum_player.pitch_scale = lerpf(
		hum_min_pitch,
		hum_max_pitch,
		_strength
	)

	if not hum_player.playing:
		hum_player.play()


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D and body.is_in_group("player") and body.is_multiplayer_authority():
		_player = body


func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player = null
		_armed = true


func _physics_process(delta: float) -> void:
	var target: float = 0.0
	_age = minf(_age + delta, 1.0)
	if is_instance_valid(_player):
		var pos: Vector3 = surface.to_local(_player.global_position + Vector3.UP * 1.45)
		var focus := Vector2(pos.x, pos.y)
		var distance: float = absf(pos.z)
		target = 1.0 - smoothstep(0.45, 2.0, distance)
		surface.set_instance_shader_parameter("focus_point", focus)

		if distance > 0.85:
			_armed = true
		if _armed:
			for index: int in _player.get_slide_collision_count():
				if _player.get_slide_collision(index).get_collider() == barrier:
					_armed = false
					_age = 0.0

					surface.set_instance_shader_parameter(
						"impact_point",
						focus
					)

					impact_player.volume_db = impact_volume
					impact_player.pitch_scale = randf_range(0.92, 1.08)
					impact_player.play()
					player_impact.emit(_player)
					break

	_strength = move_toward(_strength, target, delta * 6.0)
	_update_hum()
	surface.visible = _strength > 0.0 or _age < 1.0
	if surface.visible:
		surface.set_instance_shader_parameter("proximity", _strength)
		surface.set_instance_shader_parameter("impact_age", _age)


func deactivate() -> void:
	set_physics_process(false)

	hum_player.stop()
	impact_player.stop()

	shutdown_player.volume_db = shutdown_volume
	shutdown_player.play()

	surface.hide()
	barrier.collision_layer = 0
	$Area3D.set_deferred("monitoring", false)
