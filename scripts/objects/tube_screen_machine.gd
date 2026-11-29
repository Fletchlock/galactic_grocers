extends Node3D


enum ScreenType {
	SCROLLING_CODE,
	OSCILLOSCOPE
}

@export_group("Screen")
@export var screen_type: ScreenType = ScreenType.SCROLLING_CODE

const CRT_SHADER: Shader = preload("res://assets/shaders/crt_screen.gdshader")
const OSCILLOSCOPE_SHADER: Shader = preload("res://assets/shaders/oscilloscope_screen.gdshader")

@export_group("Button Flash")
@export var min_flash_interval: float = 1.5
@export var max_flash_interval: float = 3.0
@export var flash_energy: float = 3.0
@export var idle_energy: float = 0.0
@export var flash_duration: float = 0.8
@export var fade_duration: float = 0.5

@onready var machine_mesh: MeshInstance3D = $MeshInstance3D


var button_surfaces: Array[int] = [4, 5, 6]
var button_materials: Array[StandardMaterial3D] = []

var _last_button: int = -1


func _ready() -> void:
	_setup_screen_material()
	_setup_button_materials()
	_flash_loop()


func _setup_screen_material() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()

	match screen_type:
		ScreenType.SCROLLING_CODE:
			material.shader = CRT_SHADER

		ScreenType.OSCILLOSCOPE:
			material.shader = OSCILLOSCOPE_SHADER

	machine_mesh.set_surface_override_material(0, material)


func _setup_button_materials() -> void:
	for surface: int in button_surfaces:
		var material: StandardMaterial3D = machine_mesh.get_active_material(surface) as StandardMaterial3D

		if material == null:
			continue

		material = material.duplicate() as StandardMaterial3D
		material.emission_enabled = true
		material.emission = material.albedo_color
		material.emission_energy_multiplier = idle_energy

		machine_mesh.set_surface_override_material(surface, material)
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
