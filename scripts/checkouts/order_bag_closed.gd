extends Node3D
class_name OrderBagClosed


@export var receipt_surface_index: int = 2

@export var order_id: int = 1:
	set(value):
		order_id = value

		if is_node_ready():
			_update_receipt()


@onready var bag_mesh: MeshInstance3D = $BagMesh
@onready var receipt_viewport: SubViewport = $ReceiptViewport
@onready var order_number_label: Label = $ReceiptViewport/PanelContainer/VBoxContainer/OrderNumberLabel


func _ready() -> void:
	_setup_receipt_material()
	_update_receipt()


func _setup_receipt_material() -> void:
	var original_material: BaseMaterial3D = (
		bag_mesh.get_active_material(receipt_surface_index)
		as BaseMaterial3D
	)

	if original_material == null:
		return

	var receipt_material: BaseMaterial3D = (
		original_material.duplicate() as BaseMaterial3D
	)

	receipt_material.albedo_color = Color.WHITE
	receipt_material.albedo_texture = receipt_viewport.get_texture()

	bag_mesh.set_surface_override_material(
		receipt_surface_index,
		receipt_material
	)


func _update_receipt() -> void:
	order_number_label.text = "#%03d" % order_id
	receipt_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
