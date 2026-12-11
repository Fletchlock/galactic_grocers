extends MeshInstance3D
class_name PulsingHighlight


@export_group("Pulse Settings")
@export var minimum_alpha: float = 0.05
@export var maximum_alpha: float = 0.25
@export var pulse_duration: float = 0.75

var highlight_material: StandardMaterial3D
var pulse_tween: Tween
var highlight_active: bool = false


func _ready() -> void:
	highlight_material = mesh.surface_get_material(0) as StandardMaterial3D

	hide()


func set_highlight(enabled: bool) -> void:
	if highlight_active == enabled:
		return

	highlight_active = enabled

	if is_instance_valid(pulse_tween):
		pulse_tween.kill()

	if not enabled:
		hide()
		return

	highlight_material.albedo_color.a = minimum_alpha

	show()

	pulse_tween = create_tween()
	pulse_tween.set_loops()
	pulse_tween.set_trans(Tween.TRANS_SINE)
	pulse_tween.set_ease(Tween.EASE_IN_OUT)

	pulse_tween.tween_property(
		highlight_material,
		"albedo_color:a",
		maximum_alpha,
		pulse_duration
	)

	pulse_tween.tween_property(
		highlight_material,
		"albedo_color:a",
		minimum_alpha,
		pulse_duration
	)
