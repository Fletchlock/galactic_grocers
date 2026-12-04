extends CharacterBody3D

@export_group("Animations")
@export var idle_animation: StringName = &""
@export var swing_animation: StringName = &"low_poly_character_anims/grab_high"
@export var animation_blend: float = 0.2

@export_group("Swing Timing")
@export var min_wait_time: float = 2.0
@export var max_wait_time: float = 6.0

@onready var animation_player: AnimationPlayer = $AnimationPlayer

var _wait_time: float = 0.0
var _is_swinging: bool = false


func _ready() -> void:
	animation_player.animation_finished.connect(_on_animation_finished)

	if multiplayer.is_server():
		_start_idle()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if _is_swinging:
		return

	_wait_time -= delta

	if _wait_time <= 0.0:
		_start_swing()


func _start_idle() -> void:
	_is_swinging = false
	_wait_time = randf_range(min_wait_time, max_wait_time)

	_play_animation.rpc(idle_animation)


func _start_swing() -> void:
	_is_swinging = true

	_play_animation.rpc(swing_animation)


func _on_animation_finished(anim_name: StringName) -> void:
	if not multiplayer.is_server():
		return

	if anim_name == swing_animation:
		_start_idle()


@rpc("authority", "call_local", "reliable")
func _play_animation(anim_name: StringName) -> void:
	animation_player.play(anim_name, animation_blend)
