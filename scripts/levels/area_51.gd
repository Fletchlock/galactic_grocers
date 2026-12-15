
extends Node3D


@onready var players: Node3D = $Players
@onready var multiplayer_spawner: MultiplayerSpawner = $MultiplayerSpawner
@onready var player_spawn_points: Node3D = $PlayerSpawnPoints
@onready var tutorial_manager: TutorialManager = $TutorialManager
@onready var control_room_slider: MeshInstance3D = $StoreMesh/area_51_training/store_tutorial/control_room_slider
@onready var screen_slide_audio: AudioStreamPlayer3D = $StoreMesh/ScreenSlideAudio


@export_group("Tutorial")
@export var tutorial_start_delay: float = 2.0

@export_group("Control Room Screen")
@export var slider_start_delay: float = 1.0
@export var slider_travel_distance: float = 1.52
@export var slider_open_duration: float = 4.0

var _slider_tween: Tween

@export_group("Lighting")
@export var light_start_delay: float = 5.0
@export var light_switch_interval: float = 0.5
@export var ambient_light_step: float = 0.1
@export var ambient_light_max: float = 0.4
@export var world_environment: WorldEnvironment

@onready var spotlights: Array[SpotLight3D] = [
	$Lighting/area_51_spot_light/SpotLight3D,
	$Lighting/area_51_spot_light2/SpotLight3D,
	$Lighting/area_51_spot_light3/SpotLight3D,
	$Lighting/area_51_spot_light4/SpotLight3D
]

@export var bulb_meshes: Array[MeshInstance3D] = []
@export var bulb_surface_index: int = 0
@export var bulb_off_color: Color = Color(0.08, 0.08, 0.08)

var bulb_materials: Array[StandardMaterial3D] = []
var bulb_original_colors: Array[Color] = []

@export_group("Door Testing")
@export var enable_door_timer: bool = true
@export var door_toggle_interval: float = 10.0


var door_timer: Timer
var doors: Array[Area51AutomaticDoors] = []


func _ready() -> void:
	OrderManager.enter_tutorial_mode()
	StockOrderManager.enter_tutorial_mode()
	
	var spawn_points: Array[Marker3D] = []

	for child: Node in player_spawn_points.get_children():
		if child is Marker3D:
			spawn_points.append(child as Marker3D)
	
	players.child_entered_tree.connect(_on_player_spawned)
	
	SpawnManager.setup_level(
		players,
		multiplayer_spawner,
		spawn_points
	)

	if multiplayer.is_server():
		SpawnManager.spawn_player(multiplayer.get_unique_id())

		for peer_id: int in multiplayer.get_peers():
			SpawnManager.spawn_player(peer_id)
	
	MusicManager.player.stream = MusicManager.intro
	MusicManager.player.play()
	
	_setup_door_timer()
	_start_lighting_sequence()


func _exit_tree() -> void:
	OrderManager.exit_tutorial_mode()
	StockOrderManager.exit_tutorial_mode()


func _on_player_spawned(player: Node) -> void:
	if not player.is_multiplayer_authority():
		return

	if not player.has_method("set_movement_locked"):
		return

	if not player.is_node_ready():
		await player.ready

	if tutorial_manager.current_stage != TutorialManager.TutorialStage.INTRO:
		return

	tutorial_manager.local_player = player
	player.set_movement_locked(true)


func _setup_door_timer() -> void:
	for child: Node in get_children():
		if child is Area51AutomaticDoors:
			doors.append(child)

	if not multiplayer.is_server():
		return

	if not enable_door_timer:
		return

	door_timer = Timer.new()
	door_timer.wait_time = maxf(door_toggle_interval, 0.01)
	door_timer.one_shot = false
	door_timer.timeout.connect(_on_door_timer_timeout)
	add_child(door_timer)
	door_timer.start()


func _on_door_timer_timeout() -> void:
	for door: Area51AutomaticDoors in doors:
		door.set_locked(not door.locked)


func _start_lighting_sequence() -> void:
	world_environment.environment.ambient_light_energy = 0.0
	
	for light: SpotLight3D in spotlights:
		light.hide()

	_open_control_room_slider()

	_setup_bulb_materials()

	await get_tree().create_timer(light_start_delay).timeout

	for i: int in range(spotlights.size()):
		var light: SpotLight3D = spotlights[i]
		var audio: AudioStreamPlayer3D = light.get_parent().get_node("PowerOnAudio")

		light.show()

		bulb_materials[i].albedo_color = bulb_original_colors[i]
		bulb_materials[i].emission_enabled = true

		world_environment.environment.ambient_light_energy = minf(
			(i + 1) * ambient_light_step,
			ambient_light_max
		)

		audio.play()

		if i < spotlights.size() - 1:
			await get_tree().create_timer(light_switch_interval).timeout
	
	await get_tree().create_timer(tutorial_start_delay).timeout

	tutorial_manager.start_tutorial()


func _open_control_room_slider() -> void:
	if _slider_tween and _slider_tween.is_running():
		return
	
	await get_tree().create_timer(slider_start_delay).timeout
	
	screen_slide_audio.play()
	
	_slider_tween = create_tween()
	_slider_tween.set_trans(Tween.TRANS_LINEAR)
	_slider_tween.tween_property(
		control_room_slider,
		"position:y",
		control_room_slider.position.y + slider_travel_distance,
		slider_open_duration
	)


func _setup_bulb_materials() -> void:
	for mesh: MeshInstance3D in bulb_meshes:
		var material: StandardMaterial3D = mesh.get_active_material(
			bulb_surface_index
		).duplicate() as StandardMaterial3D

		mesh.set_surface_override_material(
			bulb_surface_index,
			material
		)

		bulb_materials.append(material)
		bulb_original_colors.append(material.albedo_color)

		material.albedo_color = bulb_off_color
		material.emission_enabled = false
