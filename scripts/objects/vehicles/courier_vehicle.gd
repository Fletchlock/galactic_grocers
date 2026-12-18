extends AIVehicle
class_name CourierVehicle


@export_group("Courier Colours")
@export var courier_body_colour: Color = Color("#FFFFFF")
@export var courier_trim_colour: Color = Color("#202024")


func _apply_vehicle_colour() -> void:
	if car_material != null:
		car_material.albedo_color = courier_body_colour

	if trim_material != null:
		trim_material.albedo_color = courier_trim_colour
