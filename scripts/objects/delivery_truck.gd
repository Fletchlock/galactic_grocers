extends Node3D


@export var cargo_clear_area: Area3D

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var door_animation_player: AnimationPlayer = $delivery_truck_door_baked/AnimationPlayer
@onready var door_collision: CollisionShape3D = $AnimatableBody3D/DoorCollisionShape3D
@onready var delivery_cargo_area: DeliveryCargoArea = $DeliveryCargoArea
@onready var exhaust_smoke: GPUParticles3D = $ExhaustParticles/ParticleSmoke

# LIGHTING
@onready var headlight_left: SpotLight3D = $Lights/HeadlightLeft
@onready var headlight_right: SpotLight3D = $Lights/HeadlightRight

@onready var brake_light_left: OmniLight3D = $Lights/BrakelightLeft
@onready var brake_light_right: OmniLight3D = $Lights/BrakelightRight

@onready var headlight_left_mesh: MeshInstance3D = $Lights/HeadlightLeftMesh
@onready var headlight_right_mesh: MeshInstance3D = $Lights/HeadlightRightMesh

# AUDIO
@onready var engine_start: AudioStreamPlayer3D = $Audio/EngineStart
@onready var engine_loop: AudioStreamPlayer3D = $Audio/EngineLoop
@onready var horn: AudioStreamPlayer3D = $Audio/Horn
@onready var door_audio: AudioStreamPlayer3D = $Audio/Door

@export_group("Audio")
@export var engine_fade_duration: float = 1.0
@export var engine_crossfade_duration: float = 0.8
@export var engine_idle_pitch: float = 1.0
@export var engine_driving_pitch: float = 1.15
@export var engine_pitch_ramp_duration: float = 1.0

@export_group("Lights")
@export var tail_light_energy: float = 0.3
@export var brake_light_energy: float = 1.5
@export var brake_light_fade_duration: float = 0.5

const DOOR_ANIMATION: String = "door_open"
const WHEEL_ANIMATION: String = "truck_wheel_rotation"
const MOVEMENT_THRESHOLD: float = 0.01


var door_is_open: bool = false
var _previous_position: Vector3 = Vector3.ZERO
var _engine_fade_tween: Tween
var _engine_loop_volume: float = -5.0
var _engine_start_volume: float = 0.0
var _engine_crossfade_tween: Tween
var _engine_pitch_tween: Tween
var _brake_light_tween: Tween

func _ready() -> void:
	_previous_position = global_position
	_engine_start_volume = engine_start.volume_db
	_engine_loop_volume = engine_loop.volume_db
	set_truck_lights(false)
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

	door_audio.stop()
	door_audio.play()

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


# ==================== Truck Audio ====================

@rpc("authority", "call_local", "reliable")
func play_engine_start() -> void:
	stop_engine_audio()

	exhaust_smoke.emitting = true

	engine_start.volume_db = _engine_start_volume
	engine_start.play()


@rpc("authority", "call_local", "reliable")
func play_engine_loop() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()

	engine_loop.volume_linear = 0.0
	engine_loop.play()

	_engine_crossfade_tween = create_tween()
	_engine_crossfade_tween.set_parallel(true)

	# Bring the idle loop in early.
	_engine_crossfade_tween.tween_property(
		engine_loop,
		"volume_linear",
		db_to_linear(_engine_loop_volume),
		engine_crossfade_duration * 0.6
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Keep the starting sound audible for longer.
	_engine_crossfade_tween.tween_property(
		engine_start,
		"volume_linear",
		0.0,
		engine_crossfade_duration * 0.6
	).set_delay(
		engine_crossfade_duration * 0.4
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	_engine_crossfade_tween.chain().tween_callback(
		_finish_engine_crossfade
	)


@rpc("authority", "call_local", "reliable")
func fade_engine_loop() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()
	exhaust_smoke.emitting = false

	if not engine_loop.playing:
		return

	_engine_fade_tween = create_tween()

	_engine_fade_tween.tween_property(
		engine_loop,
		"volume_db",
		-60.0,
		engine_fade_duration
	)

	_engine_fade_tween.tween_callback(
		engine_loop.stop
	)


@rpc("authority", "call_local", "reliable")
func play_horn() -> void:
	horn.play()


@rpc("authority", "call_local", "reliable")
func stop_engine_audio() -> void:
	_cancel_engine_fade()
	_cancel_engine_crossfade()
	_cancel_engine_pitch_tween()

	engine_start.stop()
	engine_loop.stop()

	engine_start.volume_db = _engine_start_volume
	engine_loop.volume_db = _engine_loop_volume

	engine_loop.pitch_scale = engine_idle_pitch


func _cancel_engine_fade() -> void:
	if _engine_fade_tween != null:
		if _engine_fade_tween.is_valid():
			_engine_fade_tween.kill()

	_engine_fade_tween = null


func _cancel_engine_crossfade() -> void:
	if _engine_crossfade_tween != null:
		if _engine_crossfade_tween.is_valid():
			_engine_crossfade_tween.kill()

	_engine_crossfade_tween = null


func get_engine_start_duration() -> float:
	if engine_start.stream == null:
		return 0.0

	return engine_start.stream.get_length() / engine_start.pitch_scale


func get_horn_duration() -> float:
	if horn.stream == null:
		return 0.0

	return horn.stream.get_length() / horn.pitch_scale


func _finish_engine_crossfade() -> void:
	engine_start.stop()
	engine_start.volume_db = _engine_start_volume
	engine_loop.volume_db = _engine_loop_volume


@rpc("authority", "call_local", "reliable")
func set_engine_driving_pitch(driving: bool) -> void:
	_cancel_engine_pitch_tween()

	var target_pitch: float = (
		engine_driving_pitch if driving
		else engine_idle_pitch
	)

	_engine_pitch_tween = create_tween()

	_engine_pitch_tween.tween_property(
		engine_loop,
		"pitch_scale",
		target_pitch,
		engine_pitch_ramp_duration
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _cancel_engine_pitch_tween() -> void:
	if _engine_pitch_tween != null:
		if _engine_pitch_tween.is_valid():
			_engine_pitch_tween.kill()

	_engine_pitch_tween = null


# ==================== Truck Lights ====================


@rpc("authority", "call_local", "reliable")
func set_truck_lights(enabled: bool) -> void:
	_cancel_brake_light_tween()

	headlight_left.visible = enabled
	headlight_right.visible = enabled

	headlight_left_mesh.visible = enabled
	headlight_right_mesh.visible = enabled

	brake_light_left.visible = enabled
	brake_light_right.visible = enabled

	if enabled:
		brake_light_left.light_energy = brake_light_energy
		brake_light_right.light_energy = brake_light_energy
	else:
		brake_light_left.light_energy = 0.0
		brake_light_right.light_energy = 0.0


@rpc("authority", "call_local", "reliable")
func set_brake_lights(braking: bool) -> void:
	_cancel_brake_light_tween()

	if braking:
		brake_light_left.light_energy = brake_light_energy
		brake_light_right.light_energy = brake_light_energy
		return

	_brake_light_tween = create_tween()
	_brake_light_tween.set_parallel(true)

	_brake_light_tween.tween_property(
		brake_light_left,
		"light_energy",
		tail_light_energy,
		brake_light_fade_duration
	)

	_brake_light_tween.tween_property(
		brake_light_right,
		"light_energy",
		tail_light_energy,
		brake_light_fade_duration
	)


func _cancel_brake_light_tween() -> void:
	if _brake_light_tween != null:
		if _brake_light_tween.is_valid():
			_brake_light_tween.kill()

	_brake_light_tween = null
