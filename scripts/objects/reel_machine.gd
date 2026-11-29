extends Node3D


@export_group("Button Flash")
@export var min_flash_interval: float = 2.0
@export var max_flash_interval: float = 3.5
@export var flash_energy: float = 3.0
@export var idle_energy: float = 0.0
@export var flash_duration: float = 1.2
@export var fade_duration: float = 0.5

@onready var reel_mesh: MeshInstance3D = $reel_machine_armature/Skeleton3D/reel_machine


var button_surfaces: Array[int] = [5, 6, 7]
var button_materials: Array[StandardMaterial3D] = []

var _last_button: int = -1


func _ready() -> void:
	_setup_button_materials()
	_flash_loop()


func _setup_button_materials() -> void:
	for surface: int in button_surfaces:
		var material: StandardMaterial3D = reel_mesh.get_active_material(surface) as StandardMaterial3D

		if material == null:
			continue

		material = material.duplicate() as StandardMaterial3D
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = idle_energy

		reel_mesh.set_surface_override_material(surface, material)
		button_materials.append(material)


func _flash_loop() -> void:
	while is_inside_tree():
		await get_tree().create_timer(
			randf_range(min_flash_interval, max_flash_interval)
		).timeout

		if not is_inside_tree():
			return

		_flash_random_button()


func _flash_random_button() -> void:
	if button_materials.is_empty():
		return

	var index: int = randi_range(0, button_materials.size() - 1)

	while index == _last_button and button_materials.size() > 1:
		index = randi_range(0, button_materials.size() - 1)

	_last_button = index

	var material: StandardMaterial3D = button_materials[index]

	material.emission_energy_multiplier = flash_energy

	var tween: Tween = create_tween()

	tween.tween_interval(flash_duration)

	tween.tween_property(
		material,
		"emission_energy_multiplier",
		idle_energy,
		fade_duration
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
