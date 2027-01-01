
extends Node3D


const RING_10_SCENE: PackedScene = preload(
	"res://scenes/objects/minigames/ring_10.tscn"
)
const RING_50_SCENE: PackedScene = preload(
	"res://scenes/objects/minigames/ring_50.tscn"
)
const RING_100_SCENE: PackedScene = preload(
	"res://scenes/objects/minigames/ring_100.tscn"
)

const CART_SCENE: PackedScene = preload(
	"res://scenes/levels/basketcart_cart.tscn"
)

@export_group("Game Start")
@export var intro_delay: float = 1.5
@export var intro_fade_in: float = 1.2
@export var intro_hold: float = 3.5
@export var intro_fade_out: float = 1.2
@export var screen_fade_out: float = 0.2
@export var countdown_interval: float = 1.0
@export var go_display_duration: float = 0.6


@export_group("Ring Spawning")
@export var minimum_ring_spawn_interval: float = 1.5
@export var maximum_ring_spawn_interval: float = 3.0
@export var maximum_active_rings: int = 10
@export var ring_10_weight: int = 65
@export var ring_50_weight: int = 23
@export var ring_100_weight: int = 12
@export var ground_edge_margin: float = 2.0
@export var ring_spawn_height: float = 12.0
@export var ring_transition_duration: float = 1.25
@export var minimum_ring_lifetime: float = 7.0
@export var maximum_ring_lifetime: float = 14.0
@export var ring_exit_spin_turns: float = 2.0


@export_group("Scoring")
@export_range(0.0, 2.0, 0.05) var thrower_exclusion_window: float = 0.5
@export_range(0.1, 0.49, 0.01) var ring_aperture_scale: float = 0.32
@export var ring_plane_half_depth: float = 0.6
@export var cart_scoring_center_offset: Vector3 = Vector3(0.0, 0.53, 0.0)


@export_group("Round")
@export var round_duration: float = 90.0
@export var fall_reset_height: float = -15.0
@export var recovery_check_interval: float = 0.25


@export_group("Results")
@export var results_duration: float = 10.0


var game_started: bool = false

var _round_players: Array[int] = []

var _round_time_remaining: float = 0.0
var _last_displayed_seconds: int = -1
var _recovery_timer: float = 0.0

var _cart_start_transforms: Dictionary = {}

var _ring_spawning_active: bool = false
var _next_ring_spawn_id: int = 1
var _active_ring_count: int = 0

var _ring_target_heights: Dictionary = {}
var _ring_target_rotations: Dictionary = {}

var _scores: Dictionary = {}
var _cart_previous_ring_positions: Dictionary = {}
var _player_inside_ring: Dictionary = {}
var _player_entry_times: Dictionary = {}
var _pending_ring_scores: Array[Dictionary] = []

var _results_time_remaining: float = 0.0
var _results_countdown_active: bool = false
var _last_results_second: int = -1


@onready var players: Node3D = $Players
@onready var multiplayer_spawner: MultiplayerSpawner = $MultiplayerSpawner

@onready var black_screen: ColorRect = $IntroLayer/BlackScreen
@onready var intro_label: Label = $IntroLayer/IntroLabel
@onready var countdown_label: Label = $IntroLayer/CountdownLabel

@onready var countdown_sound: AudioStreamPlayer = $CountdownSoundPlayer

@onready var survival_hud: Control = $CanvasLayer/SurvivalHUD
@onready var results_ui: Control = $CanvasLayer/ResultsUI

@onready var results_title: Label = $CanvasLayer/ResultsUI/PanelContainer/VBoxContainer/TitleLabel
@onready var results_label: Label = $CanvasLayer/ResultsUI/PanelContainer/VBoxContainer/ResultsLabel
@onready var continue_label: Label = $CanvasLayer/ResultsUI/PanelContainer/VBoxContainer/ContinueLabel

@onready var spawn_points: Array[Marker3D] = [
	$PlayerSpawnPoints/SpawnPoint1,
	$PlayerSpawnPoints/SpawnPoint2,
	$PlayerSpawnPoints/SpawnPoint3,
	$PlayerSpawnPoints/SpawnPoint4
]

@onready var ground_mesh: MeshInstance3D = $Ground/MeshInstance3D

@onready var ring_10_template: Node3D = $Ring10
@onready var ring_50_template: Node3D = $Ring50
@onready var ring_100_template: Node3D = $Ring100

@onready var timer_label: Label = $CanvasLayer/SurvivalHUD/PanelContainer/VBoxContainer/TimerLabel
@onready var players_label: Label = $CanvasLayer/SurvivalHUD/PanelContainer/VBoxContainer/PlayersLabel

@onready var starting_cart: RigidBody3D = $cart_small


# ============================================================
# INITIALIZATION
# ============================================================


func _ready() -> void:
	MusicManager.play_level_music("basketcart")
	
	_capture_ring_templates()
	_register_existing_carts()

	black_screen.color = Color.BLACK
	black_screen.modulate.a = 1.0
	black_screen.show()

	intro_label.modulate.a = 0.0
	intro_label.show()

	countdown_label.text = ""
	countdown_label.modulate.a = 0.0
	countdown_label.show()

	survival_hud.hide()
	results_ui.hide()

	timer_label.text = "01:00"
	players_label.text = "SCOREBOARD\n0"

	results_title.text = "BASKETCART"
	results_label.text = "Results"
	continue_label.text = "Waiting for next round..."

	SpawnManager.setup_level(
		players,
		multiplayer_spawner,
		spawn_points
	)

	if not TransitionManager.all_peers_loaded.is_connected(
		_on_all_peers_loaded
	):
		TransitionManager.all_peers_loaded.connect(
			_on_all_peers_loaded
		)

	print("BASKETCART: Level initialized.")


func _capture_ring_templates() -> void:
	_ring_target_heights[10] = ring_10_template.global_position.y
	_ring_target_heights[50] = ring_50_template.global_position.y
	_ring_target_heights[100] = ring_100_template.global_position.y

	_ring_target_rotations[10] = ring_10_template.global_rotation
	_ring_target_rotations[50] = ring_50_template.global_rotation
	_ring_target_rotations[100] = ring_100_template.global_rotation

	ring_10_template.queue_free()
	ring_50_template.queue_free()
	ring_100_template.queue_free()


func _register_existing_carts() -> void:
	var carts: Array[Node] = _get_carts()

	for cart_node: Node in carts:
		if not cart_node is RigidBody3D:
			continue

		var cart: RigidBody3D = cart_node as RigidBody3D
		_cart_start_transforms[cart.get_instance_id()] = cart.global_transform



func _reconcile_cart_count() -> void:
	if not multiplayer.is_server():
		return

	var target_count: int = LobbyManager.get_players().size()
	var current_carts: Array[Node] = _get_carts()

	while current_carts.size() < target_count:
		var cart_id: int = current_carts.size() + 1
		var spawn_transform: Transform3D = _get_cart_spawn_transform_for_id(cart_id)

		_spawn_extra_cart.rpc(cart_id, spawn_transform)

		current_carts.append(null)


func _get_cart_spawn_transform_for_id(cart_id: int) -> Transform3D:
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(3.5, 0.0, 0.0),
		Vector3(-3.5, 0.0, 0.0),
		Vector3(0.0, 0.0, 4.0),
		Vector3(0.0, 0.0, -4.0),
		Vector3(3.5, 0.0, 4.0),
		Vector3(-3.5, 0.0, 4.0),
		Vector3(3.5, 0.0, -4.0),
		Vector3(-3.5, 0.0, -4.0)
	]

	var offset_index: int = clampi(
		cart_id - 1,
		0,
		offsets.size() - 1
	)

	var cart_position: Vector3 = (
		starting_cart.global_position + offsets[offset_index]
	)

	return Transform3D(
		starting_cart.global_transform.basis,
		cart_position
	)


@rpc("authority", "call_local", "reliable")
func _spawn_extra_cart(
	cart_id: int,
	spawn_transform: Transform3D
) -> void:
	var cart_name: String = "BasketcartCart_%d" % cart_id

	if has_node(cart_name):
		return

	var cart: RigidBody3D = CART_SCENE.instantiate() as RigidBody3D

	if cart == null:
		push_error("BASKETCART: Failed to instantiate cart.")
		return

	cart.name = cart_name
	cart.add_to_group("blocks_truck_departure")
	cart.set_multiplayer_authority(1)

	add_child(cart)

	cart.global_transform = spawn_transform

	_cart_start_transforms[cart.get_instance_id()] = spawn_transform



func _get_carts() -> Array[Node]:
	var carts: Array[Node] = get_tree().get_nodes_in_group(
		"blocks_truck_departure"
	)

	if is_instance_valid(starting_cart) and not carts.has(starting_cart):
		carts.append(starting_cart)

	return carts


# ============================================================
# PROCESS
# ============================================================


func _process(_delta: float) -> void:
	_set_local_player_movement_locked(not game_started)

	# Each peer checks and respawns its own player.
	if game_started:
		_check_local_player_fall()


func _set_local_player_movement_locked(locked: bool) -> void:
	var local_peer_id: int = multiplayer.get_unique_id()

	var player: Node = players.get_node_or_null(
		str(local_peer_id)
	)

	if player == null:
		return

	player.movement_locked = locked or $BasketCartUFO.is_local_captive()

	if player.network_first_person:
		player.call("_set_perspective", false)
		player.set("_target_zoom", player.max_zoom)

		var spring_arm: SpringArm3D = player.get_node(
			"SpringArmPivot/SpringArm3D"
		)

		spring_arm.spring_length = player.max_zoom


# ============================================================
# MULTIPLAYER LEVEL START
# ============================================================


func _on_all_peers_loaded(level_path: String) -> void:
	if level_path != scene_file_path:
		return

	if not multiplayer.is_server():
		return

	print("BASKETCART: All players loaded. Starting intro.")

	_start_intro_sequence()


func _start_intro_sequence() -> void:
	if not multiplayer.is_server():
		return

	_play_intro.rpc()

	var intro_duration: float = (
		intro_delay
		+ intro_fade_in
		+ intro_hold
		+ intro_fade_out
		+ screen_fade_out
	)

	await get_tree().create_timer(
		intro_duration - screen_fade_out - 0.15
	).timeout

	if not is_inside_tree():
		return

	var connected_players: Dictionary = LobbyManager.get_players()
	var peer_ids: Array[int] = []

	for peer_id_key in connected_players.keys():
		var peer_id: int = int(peer_id_key)
		peer_ids.append(peer_id)

	# Synchronize spawn-point assignments across all peers.
	_sync_round_players.rpc(peer_ids)

	for peer_id: int in peer_ids:
		SpawnManager.spawn_player(peer_id)

	_reconcile_cart_count()

	print("BASKETCART: Players spawned.")


@rpc("authority", "call_local", "reliable")
func _sync_round_players(peer_ids: Array[int]) -> void:
	_round_players = peer_ids.duplicate()


# ============================================================
# INTRO ANIMATION
# ============================================================


@rpc("authority", "call_local", "reliable")
func _play_intro() -> void:
	_play_intro_animation()


func _play_intro_animation() -> void:
	black_screen.modulate.a = 1.0
	black_screen.show()

	intro_label.modulate.a = 0.0
	intro_label.show()

	countdown_label.text = ""
	countdown_label.modulate.a = 0.0

	await get_tree().create_timer(intro_delay).timeout

	if not is_inside_tree():
		return

	var tween_in: Tween = create_tween()
	tween_in.tween_property(
		intro_label,
		"modulate:a",
		1.0,
		intro_fade_in
	)

	await tween_in.finished

	if not is_inside_tree():
		return

	await get_tree().create_timer(intro_hold).timeout

	if not is_inside_tree():
		return

	var tween_out: Tween = create_tween()
	tween_out.tween_property(
		intro_label,
		"modulate:a",
		0.0,
		intro_fade_out
	)

	await tween_out.finished

	if not is_inside_tree():
		return

	var screen_tween: Tween = create_tween()
	screen_tween.tween_property(
		black_screen,
		"modulate:a",
		0.0,
		screen_fade_out
	)

	await screen_tween.finished

	if not is_inside_tree():
		return

	black_screen.hide()
	intro_label.hide()

	_start_countdown()


# ============================================================
# COUNTDOWN
# ============================================================


func _start_countdown() -> void:
	if not multiplayer.is_server():
		return

	for number: int in [3, 2, 1]:
		_show_countdown.rpc(str(number))

		await get_tree().create_timer(countdown_interval).timeout

		if not is_inside_tree():
			return

	_show_countdown.rpc("GO!")

	await get_tree().create_timer(go_display_duration).timeout

	if not is_inside_tree():
		return

	_start_game.rpc()
	_hide_countdown.rpc()


@rpc("authority", "call_local", "reliable")
func _start_game() -> void:
	game_started = true
	$BasketCartUFO.start_round()
	$IceAudio.start_round()

	_round_time_remaining = round_duration
	_last_displayed_seconds = -1
	_recovery_timer = 0.0

	_results_time_remaining = 0.0
	_results_countdown_active = false
	_last_results_second = -1

	_scores.clear()

	var connected_players: Dictionary = LobbyManager.get_players()
	for peer_id_key in connected_players.keys():
		_scores[int(peer_id_key)] = 0

	_update_score_label()
	_update_timer_display()

	results_ui.hide()
	survival_hud.show()

	print("BASKETCART: Game started!")

	if multiplayer.is_server():
		_start_ring_spawning()


@rpc("authority", "call_local", "reliable")
func _show_countdown(value: String) -> void:
	countdown_label.text = value
	countdown_label.modulate.a = 1.0

	if value == "3":
		countdown_sound.play()


@rpc("authority", "call_local", "reliable")
func _hide_countdown() -> void:
	countdown_label.modulate.a = 0.0
	countdown_label.text = ""


# ============================================================
# PLAYER RESPAWNING
# ============================================================


func _check_local_player_fall() -> void:
	var peer_id: int = multiplayer.get_unique_id()

	var player: CharacterBody3D = players.get_node_or_null(
		str(peer_id)
	) as CharacterBody3D

	if player == null:
		return

	if not player.is_multiplayer_authority():
		return

	if player.global_position.y > fall_reset_height:
		return

	_respawn_local_player(player, peer_id)


func _respawn_local_player(
	player: CharacterBody3D,
	peer_id: int
) -> void:
	var spawn_index: int = _round_players.find(peer_id)

	if spawn_index < 0 or spawn_index >= spawn_points.size():
		return

	player.global_transform = spawn_points[spawn_index].global_transform
	player.velocity = Vector3.ZERO

	# Clear remaining knockback and conveyor forces.
	player.set("knockback_velocity", Vector3.ZERO)
	player.set("conveyor_velocity", Vector3.ZERO)

	print("BASKETCART: Player ", peer_id, " respawned.")


# ============================================================
# ROUND TIMER AND CART RECOVERY
# ============================================================


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return

	# The results countdown continues after gameplay has stopped.
	if _results_countdown_active:
		_update_results_countdown(delta)
		return

	if not game_started:
		return

	_round_time_remaining = maxf(
		0.0,
		_round_time_remaining - delta
	)

	var displayed_seconds: int = ceili(_round_time_remaining)

	if displayed_seconds != _last_displayed_seconds:
		_last_displayed_seconds = displayed_seconds
		_update_timer_label.rpc(_round_time_remaining)

	_recovery_timer += delta

	if _recovery_timer >= recovery_check_interval:
		_recovery_timer = 0.0
		_check_cart_recovery()

	_update_player_ring_entries()
	_detect_cart_ring_crossings()
	_resolve_pending_scores()

	if _round_time_remaining <= 0.0:
		_end_round.rpc()


func _check_cart_recovery() -> void:
	var carts: Array[Node] = _get_carts()

	for cart_node: Node in carts:
		if not is_instance_valid(cart_node):
			continue

		if not cart_node is RigidBody3D:
			continue

		var cart: RigidBody3D = cart_node as RigidBody3D
		var cart_id: int = cart.get_instance_id()

		if not _cart_start_transforms.has(cart_id):
			_cart_start_transforms[cart_id] = cart.global_transform

		if cart.global_position.y >= fall_reset_height:
			continue

		print(
			"BASKETCART: Cart ",
			cart.name,
			" fell out of the arena. Resetting."
		)

		_reset_cart(cart)


func _reset_cart(cart: RigidBody3D) -> void:
	var cart_id: int = cart.get_instance_id()

	if not _cart_start_transforms.has(cart_id):
		return

	var starting_transform: Transform3D = _cart_start_transforms[cart_id]

	cart.freeze = true
	cart.global_transform = starting_transform
	cart.linear_velocity = Vector3.ZERO
	cart.angular_velocity = Vector3.ZERO

	cart.set("last_release_peer_id", 0)
	cart.set("is_being_pushed", false)
	cart.set("player_character", null)

	cart.freeze = false
	cart.sleeping = false


@rpc("authority", "call_local", "reliable")
func _update_timer_label(time_remaining: float) -> void:
	var total_seconds: int = ceili(time_remaining)
	var minutes: int = floori(float(total_seconds) / 60)
	var seconds: int = total_seconds % 60

	timer_label.text = "%02d:%02d" % [minutes, seconds]


func _update_timer_display() -> void:
	var total_seconds: int = ceili(_round_time_remaining)
	var minutes: int = floori(float(total_seconds) / 60)
	var seconds: int = total_seconds % 60

	timer_label.text = "%02d:%02d" % [minutes, seconds]

	_last_displayed_seconds = total_seconds


# ============================================================
# ROUND END AND RESULTS
# ============================================================


@rpc("authority", "call_local", "reliable")
func _end_round() -> void:
	if not game_started:
		return

	game_started = false
	$BasketCartUFO.stop_round()
	$IceAudio.stop_round()
	_ring_spawning_active = false

	_round_time_remaining = 0.0
	timer_label.text = "00:00"

	_show_round_results()

	print("BASKETCART: Round ended.")

	if multiplayer.is_server():
		_results_time_remaining = results_duration
		_results_countdown_active = true
		_last_results_second = -1

		_broadcast_results_countdown()


func _show_round_results() -> void:
	survival_hud.hide()
	results_ui.show()

	results_title.text = "BASKETCART"
	results_label.text = _build_results_text()

	continue_label.text = "Waiting for next round..."


func _build_results_text() -> String:
	var peer_ids: Array = _scores.keys()

	peer_ids.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			return int(_scores.get(a, 0)) > int(_scores.get(b, 0))
	)

	var lines: PackedStringArray = []

	if peer_ids.is_empty():
		lines.append("No scores recorded.")
		return "\n".join(lines)

	var previous_score: int = -1
	var current_rank: int = 0

	for index: int in range(peer_ids.size()):
		var peer_id: int = int(peer_ids[index])
		var score: int = int(_scores.get(peer_ids[index], 0))

		if score != previous_score:
			current_rank = index + 1
			previous_score = score

		var rank_text: String = str(current_rank) + "."

		match current_rank:
			1:
				rank_text = "1st"
			2:
				rank_text = "2nd"
			3:
				rank_text = "3rd"

		lines.append(
			"%s  %s  —  %s points" % [
				rank_text,
				_get_player_display_name(peer_id),
				str(score)
			]
		)

	return "\n".join(lines)


func _update_results_countdown(delta: float) -> void:
	if not multiplayer.is_server():
		return

	if not _results_countdown_active:
		return

	_results_time_remaining = maxf(
		0.0,
		_results_time_remaining - delta
	)

	var displayed_seconds: int = ceili(_results_time_remaining)

	if displayed_seconds != _last_results_second:
		_last_results_second = displayed_seconds
		_broadcast_results_countdown()

	if _results_time_remaining <= 0.0:
		_results_countdown_active = false
		_on_results_countdown_finished()


func _broadcast_results_countdown() -> void:
	var seconds: int = ceili(_results_time_remaining)
	_sync_results_countdown.rpc(seconds)


@rpc("authority", "call_local", "reliable")
func _sync_results_countdown(seconds: int) -> void:
	continue_label.text = "Continuing in %d..." % seconds


func _on_results_countdown_finished() -> void:
	if not multiplayer.is_server():
		return

	print("BASKETCART: Results finished. Returning to grocery store.")

	TransitionManager.return_to_grocery_store()


# ============================================================
# RING SPAWNING
# ============================================================


func _start_ring_spawning() -> void:
	if _ring_spawning_active:
		return

	_ring_spawning_active = true

	_spawn_random_ring()
	_ring_spawn_loop()


func _ring_spawn_loop() -> void:
	while game_started and is_inside_tree():
		var wait_time: float = randf_range(
			minimum_ring_spawn_interval,
			maximum_ring_spawn_interval
		)

		await get_tree().create_timer(wait_time).timeout

		if not is_inside_tree() or not game_started:
			return

		if _active_ring_count >= maximum_active_rings:
			continue

		_spawn_random_ring()


func _spawn_random_ring() -> void:
	if not multiplayer.is_server():
		return

	if _active_ring_count >= maximum_active_rings:
		return

	if ground_mesh == null or ground_mesh.mesh == null:
		push_warning("BASKETCART: Ground mesh is unavailable.")
		return

	var ring_type: int = _choose_ring_type()
	var target_position: Vector3 = _get_random_ground_position(
		ring_type
	)

	var saved_target_rotation: Vector3 = _ring_target_rotations.get(
		ring_type,
		Vector3.ZERO
	)

	# Keep the original orientation during the entrance animation.
	var start_rotation: Vector3 = Vector3(
		0.0,
		saved_target_rotation.y,
		0.0
	)

	# Randomize the final Y rotation once the ring reaches its position.
	var target_rotation: Vector3 = Vector3(
		0.0,
		saved_target_rotation.y + randf_range(-PI, PI),
		0.0
	)

	var lifetime: float = randf_range(
		minimum_ring_lifetime,
		maximum_ring_lifetime
	)

	var spawn_id: int = _next_ring_spawn_id
	_next_ring_spawn_id += 1

	var spawn_position: Vector3 = (
		target_position + Vector3.UP * ring_spawn_height
	)

	_active_ring_count += 1

	_spawn_ring.rpc(
		ring_type,
		spawn_id,
		spawn_position,
		target_position,
		start_rotation,
		target_rotation
	)

	print(
		"BASKETCART: Spawned ",
		ring_type,
		"-point ring. Active rings: ",
		_active_ring_count
	)

	_run_ring_lifecycle(
		spawn_id,
		target_position,
		start_rotation,
		lifetime
	)


func _choose_ring_type() -> int:
	var weight_10: int = maxi(0, ring_10_weight)
	var weight_50: int = maxi(0, ring_50_weight)
	var weight_100: int = maxi(0, ring_100_weight)

	var total_weight: int = weight_10 + weight_50 + weight_100

	if total_weight <= 0:
		return 10

	var roll: int = randi_range(1, total_weight)

	if roll <= weight_10:
		return 10

	roll -= weight_10

	if roll <= weight_50:
		return 50

	return 100


func _get_random_ground_position(ring_type: int) -> Vector3:
	var ground_bounds: AABB = (
		ground_mesh.global_transform
		* ground_mesh.mesh.get_aabb()
	)

	var minimum_x: float = (
		ground_bounds.position.x + ground_edge_margin
	)
	var maximum_x: float = (
		ground_bounds.end.x - ground_edge_margin
	)
	var minimum_z: float = (
		ground_bounds.position.z + ground_edge_margin
	)
	var maximum_z: float = (
		ground_bounds.end.z - ground_edge_margin
	)

	var target_y: float = _ring_target_heights.get(
		ring_type,
		4.0
	)

	return Vector3(
		randf_range(minimum_x, maximum_x),
		target_y,
		randf_range(minimum_z, maximum_z)
	)


func _get_ring_scene(ring_type: int) -> PackedScene:
	match ring_type:
		10:
			return RING_10_SCENE
		50:
			return RING_50_SCENE
		100:
			return RING_100_SCENE

	return RING_10_SCENE


@rpc("authority", "call_local", "reliable")
func _spawn_ring(
	ring_type: int,
	spawn_id: int,
	spawn_position: Vector3,
	target_position: Vector3,
	start_rotation: Vector3,
	target_rotation: Vector3
) -> void:
	var ring_scene: PackedScene = _get_ring_scene(ring_type)
	var ring: Node3D = ring_scene.instantiate() as Node3D

	if ring == null:
		push_error("BASKETCART: Failed to instantiate ring scene.")
		return

	ring.name = "RingSpawn_%d_%d" % [ring_type, spawn_id]
	add_child(ring)

	ring.set_meta("ring_spawn_id", spawn_id)
	ring.set_meta("ring_type", ring_type)
	ring.set_meta("scored_cart_ids", {})

	ring.global_position = spawn_position
	ring.global_rotation = start_rotation

	var spawn_tween: Tween = ring.create_tween()
	spawn_tween.set_parallel(true)

	spawn_tween.tween_property(
		ring,
		"global_position",
		target_position,
		ring_transition_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	spawn_tween.tween_property(
		ring,
		"global_rotation",
		target_rotation,
		ring_transition_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _run_ring_lifecycle(
	spawn_id: int,
	target_position: Vector3,
	start_rotation: Vector3,
	lifetime: float
) -> void:
	await get_tree().create_timer(ring_transition_duration).timeout

	if not is_inside_tree():
		return

	await get_tree().create_timer(lifetime).timeout

	if not is_inside_tree():
		return

	var exit_position: Vector3 = (
		target_position + Vector3.UP * ring_spawn_height
	)

	var spin_amount: float = TAU * ring_exit_spin_turns
	var exit_rotation: Vector3 = start_rotation + Vector3(
		0.0,
		spin_amount,
		0.0
	)

	_despawn_ring.rpc(
		spawn_id,
		exit_position,
		exit_rotation
	)


@rpc("authority", "call_local", "reliable")
func _despawn_ring(
	spawn_id: int,
	exit_position: Vector3,
	exit_rotation: Vector3
) -> void:
	var ring: Node3D = _find_spawned_ring(spawn_id)

	if ring == null:
		return

	if bool(ring.get_meta("ring_exit_started", false)):
		return

	ring.set_meta("ring_exit_started", true)

	if multiplayer.is_server():
		_active_ring_count = maxi(0, _active_ring_count - 1)

	# The ring remains available for scoring while it exits.
	var exit_tween: Tween = ring.create_tween()
	exit_tween.set_parallel(true)

	exit_tween.tween_property(
		ring,
		"global_position",
		exit_position,
		ring_transition_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	exit_tween.tween_property(
		ring,
		"global_rotation",
		exit_rotation,
		ring_transition_duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	exit_tween.finished.connect(ring.queue_free)


# ============================================================
# PLAYER / RING ENTRY TRACKING
# ============================================================


func _update_player_ring_entries() -> void:
	var player_nodes: Array[Node] = get_tree().get_nodes_in_group("player")

	for ring_node: Node in get_children():
		if not ring_node is Node3D:
			continue

		if not ring_node.has_meta("ring_spawn_id"):
			continue

		var ring: Node3D = ring_node as Node3D
		var spawn_id: int = int(ring.get_meta("ring_spawn_id"))
		var ring_id: String = str(spawn_id)
		var geometry: Dictionary = _get_ring_scoring_geometry(ring)

		for player_node: Node in player_nodes:
			if not player_node is Node3D:
				continue

			var player: Node3D = player_node as Node3D
			var peer_id: int = int(str(player.name))

			if peer_id <= 0:
				peer_id = player.get_multiplayer_authority()

			if peer_id <= 0:
				continue

			var local_position: Vector3 = _get_ring_plane_position(
				ring.to_local(player.global_position),
				geometry
			)

			var aperture: Vector2 = geometry["aperture"]

			var inside: bool = (
				absf(local_position.z) <= ring_plane_half_depth
				and absf(local_position.x) <= aperture.x
				and absf(local_position.y) <= aperture.y
			)

			var state_key: String = "%s:%s" % [
				ring_id,
				str(peer_id)
			]

			var was_inside: bool = bool(
				_player_inside_ring.get(state_key, false)
			)

			if inside and not was_inside:
				_player_entry_times[state_key] = _get_scoring_time()

			_player_inside_ring[state_key] = inside


# ============================================================
# CART / RING CROSSING DETECTION
# ============================================================


func _detect_cart_ring_crossings() -> void:
	var carts: Array[Node] = _get_carts()

	for ring_node: Node in get_children():
		if not ring_node is Node3D:
			continue

		if not ring_node.has_meta("ring_spawn_id"):
			continue

		var ring: Node3D = ring_node as Node3D
		var spawn_id: int = int(ring.get_meta("ring_spawn_id"))
		var ring_key: String = str(spawn_id)

		var scored_ids: Dictionary = ring.get_meta(
			"scored_cart_ids",
			{}
		)

		var geometry: Dictionary = _get_ring_scoring_geometry(ring)

		for cart_node: Node in carts:
			if not cart_node is RigidBody3D:
				continue

			var cart: RigidBody3D = cart_node as RigidBody3D

			if bool(cart.get("is_being_pushed")):
				continue

			var thrower_id: int = int(
				cart.get("last_release_peer_id")
			)

			if thrower_id <= 0:
				continue

			var cart_id: int = cart.get_instance_id()

			if scored_ids.has(cart_id):
				continue

			var cart_center: Vector3 = (
				cart.global_transform * cart_scoring_center_offset
			)

			var local_position: Vector3 = _get_ring_plane_position(
				ring.to_local(cart_center),
				geometry
			)

			var pair_key: String = "%s:%s" % [
				ring_key,
				str(cart_id)
			]

			if not _cart_previous_ring_positions.has(pair_key):
				_cart_previous_ring_positions[pair_key] = local_position
				continue

			var previous_position: Vector3 = (
				_cart_previous_ring_positions[pair_key]
			)

			_cart_previous_ring_positions[pair_key] = local_position

			var crossed_plane: bool = (
				(
					previous_position.z < 0.0
					and local_position.z >= 0.0
				)
				or (
					previous_position.z > 0.0
					and local_position.z <= 0.0
				)
			)

			if not crossed_plane:
				continue

			var travel: float = (
				previous_position.z
				/ (previous_position.z - local_position.z)
			)

			var crossing_position: Vector3 = previous_position.lerp(
				local_position,
				travel
			)

			var aperture: Vector2 = geometry["aperture"]

			if absf(crossing_position.x) > aperture.x:
				continue

			if absf(crossing_position.y) > aperture.y:
				continue

			# A cart can only attempt this ring once.
			scored_ids[cart_id] = true
			ring.set_meta("scored_cart_ids", scored_ids)

			var thrower_entry_key: String = "%s:%s" % [
				ring_key,
				str(thrower_id)
			]

			_pending_ring_scores.append({
				"ring_id": spawn_id,
				"cart_id": cart_id,
				"thrower_id": thrower_id,
				"ring_frame": _score_frame(ring, geometry),
				"points": int(ring.get_meta("ring_type", 10)),
				"crossing_time": _get_scoring_time(),
				"thrower_inside_at_crossing": bool(
					_player_inside_ring.get(thrower_entry_key, false)
				)
			})


# ============================================================
# RING GEOMETRY
# ============================================================


func _get_ring_scoring_geometry(ring: Node3D) -> Dictionary:
	if ring.has_meta("scoring_geometry"):
		return ring.get_meta("scoring_geometry")

	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_ring_meshes(ring, mesh_nodes)

	var bounds: AABB
	var has_bounds: bool = false

	for mesh_instance: MeshInstance3D in mesh_nodes:
		if mesh_instance.mesh == null:
			continue

		var mesh_to_ring: Transform3D = (
			ring.global_transform.affine_inverse()
			* mesh_instance.global_transform
		)

		var mesh_bounds: AABB = (
			mesh_to_ring * mesh_instance.mesh.get_aabb()
		)

		if not has_bounds:
			bounds = mesh_bounds
			has_bounds = true
		else:
			bounds = bounds.expand(mesh_bounds.position)
			bounds = bounds.expand(mesh_bounds.end)

	if not has_bounds:
		bounds = AABB(
			Vector3(-1.0, -1.0, -0.1),
			Vector3(2.0, 2.0, 0.2)
		)

	var dimensions: Vector3 = bounds.size
	var normal_axis: int = 2

	if (
		dimensions.x <= dimensions.y
		and dimensions.x <= dimensions.z
	):
		normal_axis = 0
	elif (
		dimensions.y <= dimensions.x
		and dimensions.y <= dimensions.z
	):
		normal_axis = 1

	var plane_axes: Array[int] = []

	for axis: int in range(3):
		if axis != normal_axis:
			plane_axes.append(axis)

	var geometry: Dictionary = {
		"center": bounds.get_center(),
		"radius": dimensions[plane_axes[0]] * 0.5,
		"normal_axis": normal_axis,
		"plane_axis_x": plane_axes[0],
		"plane_axis_y": plane_axes[1],
		"aperture": Vector2(
			dimensions[plane_axes[0]] * ring_aperture_scale,
			dimensions[plane_axes[1]] * ring_aperture_scale
		)
	}

	ring.set_meta("scoring_geometry", geometry)

	return geometry


# Snapshot the hoop before the thrower exclusion window. Its exit tween
# can move or free the original mesh before the score is confirmed.
func _score_frame(ring: Node3D, geometry: Dictionary) -> Transform3D:
	var axes: Basis = ring.global_basis
	var horizontal: Vector3 = axes[int(geometry["plane_axis_x"])]
	var vertical: Vector3 = axes[int(geometry["plane_axis_y"])]
	var plane: Basis = Basis(horizontal, vertical, horizontal.cross(vertical).normalized())
	var radius: float = geometry["radius"]
	return Transform3D(plane.scaled(Vector3.ONE * radius), ring.to_global(geometry["center"]))


func _collect_ring_meshes(
	node: Node,
	output: Array[MeshInstance3D]
) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)

	for child: Node in node.get_children():
		_collect_ring_meshes(child, output)


func _get_ring_plane_position(
	local_position: Vector3,
	geometry: Dictionary
) -> Vector3:
	var center: Vector3 = geometry["center"]
	var axis_x: int = int(geometry["plane_axis_x"])
	var axis_y: int = int(geometry["plane_axis_y"])
	var normal_axis: int = int(geometry["normal_axis"])

	return Vector3(
		local_position[axis_x] - center[axis_x],
		local_position[axis_y] - center[axis_y],
		local_position[normal_axis] - center[normal_axis]
	)


# ============================================================
# SCORE VALIDATION
# ============================================================


func _resolve_pending_scores() -> void:
	var now: float = _get_scoring_time()

	for index: int in range(
		_pending_ring_scores.size() - 1,
		-1,
		-1
	):
		var pending: Dictionary = _pending_ring_scores[index]
		var crossing_time: float = float(pending["crossing_time"])

		if now < crossing_time + thrower_exclusion_window:
			continue

		_pending_ring_scores.remove_at(index)

		var thrower_id: int = int(pending["thrower_id"])

		var entry_key: String = "%s:%s" % [
			str(pending["ring_id"]),
			str(thrower_id)
		]

		var last_entry: float = float(
			_player_entry_times.get(entry_key, -INF)
		)

		var thrower_was_inside_at_crossing: bool = bool(
			pending["thrower_inside_at_crossing"]
		)

		if (
			thrower_was_inside_at_crossing
			or last_entry >= crossing_time - thrower_exclusion_window
		):
			continue

		_award_ring_points(
			thrower_id,
			int(pending["points"]),
			int(pending["ring_id"]),
			pending["ring_frame"]
		)


func _award_ring_points(
	peer_id: int,
	points: int,
	spawn_id: int,
	ring_frame: Transform3D
) -> void:
	_scores[peer_id] = int(_scores.get(peer_id, 0)) + points

	_sync_scores.rpc(_scores.duplicate(true), peer_id, points, ring_frame)
	_begin_scored_ring_exit(spawn_id)

	print(
		"BASKETCART: Player ",
		peer_id,
		" scored ",
		points,
		" points."
	)


@rpc("authority", "call_local", "reliable")
func _sync_scores(
	score_data: Dictionary,
	scorer_id: int,
	points: int,
	ring_frame: Transform3D
) -> void:
	$ScoreAudio.play_score(scorer_id, points, ring_frame.origin)
	_scores = score_data.duplicate(true)
	_update_score_label()
	$ScoreEffects.play_score(scorer_id, points, ring_frame, players_label.get_theme_font("font"))


func _get_player_display_name(peer_id: int) -> String:
	var player_name: String = str(
		LobbyManager.get_player_name(peer_id)
	).strip_edges()

	if player_name.is_empty() or player_name == "<null>":
		return "Player"

	return player_name


func _update_score_label() -> void:
	var peer_ids: Array = _scores.keys()
	peer_ids.sort()

	players_label.text = "SCOREBOARD" if not peer_ids.is_empty() else "SCOREBOARD\n0"
	for peer_id: int in peer_ids:
		var row: Label = $ScoreEffects.score_row(players_label, peer_id)
		row.text = "%s: %s" % [_get_player_display_name(peer_id), str(_scores[peer_id])]


func _begin_scored_ring_exit(spawn_id: int) -> void:
	var ring: Node3D = _find_spawned_ring(spawn_id)

	if ring == null:
		return

	if bool(ring.get_meta("ring_exit_started", false)):
		return

	var exit_position: Vector3 = (
		ring.global_position + Vector3.UP * ring_spawn_height
	)

	var exit_rotation: Vector3 = ring.global_rotation + Vector3(
		0.0,
		TAU * ring_exit_spin_turns,
		0.0
	)

	_despawn_ring.rpc(
		spawn_id,
		exit_position,
		exit_rotation
	)


func _get_scoring_time() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _find_spawned_ring(spawn_id: int) -> Node3D:
	for child: Node in get_children():
		if not child is Node3D:
			continue

		if not child.has_meta("ring_spawn_id"):
			continue

		if int(child.get_meta("ring_spawn_id")) == spawn_id:
			return child as Node3D

	return null
