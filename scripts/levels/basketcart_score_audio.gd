extends Node

const CHIMES: Dictionary[int, AudioStream] = {
	10: preload("res://assets/sounds/basketcart/ring_bronze.wav"),
	50: preload("res://assets/sounds/basketcart/ring_silver.wav"),
	100: preload("res://assets/sounds/basketcart/ring_gold.wav"),
}

@export_range(-60.0, 0.0) var local_db: float = -5.0
@export_range(-60.0, 0.0) var other_db: float = -15.0
@export_range(0.5, 1.0) var other_pitch: float = 0.82
@export_range(0.0, 30.0) var duck_db: float = 12.0
@export var hear_other_scores: bool = true

var _local: AudioStreamPlayer
var _other: AudioStreamPlayer3D


func play_score(scorer_id: int, points: int, ring_position: Vector3) -> void:
	var chime: AudioStream = CHIMES.get(points)
	if chime == null:
		return
	if scorer_id == multiplayer.get_unique_id():
		_play_local(chime)
	elif hear_other_scores:
		_play_other(chime, ring_position)


func _play_local(chime: AudioStream) -> void:
	# Keep the scoring player's attack clear even if another ring just sounded.
	if is_instance_valid(_other):
		_other.volume_db = other_db - duck_db
	if is_instance_valid(_local):
		_local.volume_db = local_db - 9.0

	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	add_child(voice)
	voice.bus = &"SFX"
	voice.volume_db = local_db
	voice.stream = chime
	_local = voice
	voice.finished.connect(voice.queue_free)
	voice.play()


func _play_other(chime: AudioStream, ring_position: Vector3) -> void:
	# Fade the previous remote cue so a cluster of scores doesn't stack.
	if is_instance_valid(_other):
		var fade: Tween = _other.create_tween()
		fade.tween_property(_other, "volume_db", -70.0, 0.09)
		fade.tween_callback(_other.queue_free)

	var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	add_child(voice)
	voice.global_position = ring_position
	voice.bus = &"SFX"
	voice.stream = chime
	voice.pitch_scale = other_pitch
	voice.volume_db = other_db - duck_db if is_instance_valid(_local) else other_db
	# Linear distance falloff with no close-range gain.
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	voice.max_distance = 85.0
	_other = voice
	voice.finished.connect(voice.queue_free)
	voice.play()
