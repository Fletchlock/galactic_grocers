extends CharacterBody3D

@export_group("Animations")
@export var idle_animation: StringName = &""
@export var swing_animation: StringName = &"low_poly_character_anims/swing_mop"
@export var animation_blend: float = 0.2

@export_group("Swing Timing")
@export var min_wait_time: float = 2.0
@export var max_wait_time: float = 6.0

@export_group("Blink")
@export var blink_min_time: float = 2.5
@export var blink_max_time: float = 6.5
@export var blink_duration: float = 0.14
@export var blink_min_value: float = 0.32
@export var blink_max_value: float = 1.65
@export_range(0.0, 1.0) var double_blink_chance: float = 0.08
@export var double_blink_delay: float = 0.10


@export_group("Idle Look")
@export var look_distance: float = 25.0
@export var look_speed: float = 5.0
@export var look_back_speed: float = 1.0
@export_range(0.0, 180.0) var look_angle: float = 70.0

@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var body_mesh: MeshInstance3D = $Armature/Skeleton3D/npc_shopper_01
@onready var players_node: Node3D = $"../../../Players"
@onready var look_at_modifier: LookAtModifier3D = $Armature/Skeleton3D/LookAtModifier3D

var _wait_time: float = 0.0
var _is_swinging: bool = false
var blink_timer: float = 0.0
var blink_progress: float = -1.0
var double_blink_pending: bool = false

var look_target: Node3D = null

func _ready() -> void:
	animation_player.animation_finished.connect(_on_animation_finished)

	blink_timer = randf_range(blink_min_time, blink_max_time)
	look_at_modifier.influence = 0.0

	if multiplayer.is_server():
		_start_idle()


func _process(delta: float) -> void:
	blink(delta)
	update_idle_look(delta)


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


# ============================================================
# BLINK
# ============================================================

func blink(delta: float) -> void:
	if blink_progress < 0.0:
		blink_timer -= delta

		if blink_timer <= 0.0:
			blink_progress = 0.0
	else:
		blink_progress = minf(
			blink_progress + delta / blink_duration,
			1.0
		)

		var blink_amount: float = lerp(
			blink_min_value,
			blink_max_value,
			1.0 - abs(blink_progress * 2.0 - 1.0)
		)

		body_mesh.set_blend_shape_value(0, blink_amount)

		if blink_progress >= 1.0:
			blink_progress = -1.0

			if double_blink_pending:
				double_blink_pending = false
				blink_timer = randf_range(
					blink_min_time,
					blink_max_time
				)
			elif randf() < double_blink_chance:
				double_blink_pending = true
				blink_timer = double_blink_delay
			else:
				blink_timer = randf_range(
					blink_min_time,
					blink_max_time
				)
				

# ============================================================
# IDLE LOOK
# ============================================================

func update_idle_look(delta: float) -> void:
	look_target = find_nearest_player()

	if look_target != null:
		look_at_modifier.target_node = (
			look_target.get_node("LookTarget").get_path()
		)

		look_at_modifier.influence = move_toward(
			look_at_modifier.influence,
			1.0,
			look_speed * delta
		)
	else:
		look_at_modifier.influence = move_toward(
			look_at_modifier.influence,
			0.0,
			look_back_speed * delta
		)


func find_nearest_player() -> Node3D:
	var nearest_player: Node3D = null
	var nearest_distance: float = look_distance
	var max_angle: float = deg_to_rad(look_angle)
	var min_dot: float = cos(max_angle)

	for player in players_node.get_children():
		if player == self or not player is CharacterBody3D:
			continue

		if not player.has_node("LookTarget"):
			continue

		var to_player: Vector3 = (
			player.global_position - global_position
		)

		to_player.y = 0.0

		var distance: float = to_player.length()

		if distance >= nearest_distance:
			continue

		var direction: Vector3 = to_player.normalized()
		var forward: Vector3 = -$Armature.global_transform.basis.z

		forward.y = 0.0
		forward = forward.normalized()

		if forward.dot(direction) < min_dot:
			continue

		nearest_distance = distance
		nearest_player = player

	return nearest_player
