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

var is_carried: bool = false


func _ready() -> void:
	if is_carried:
		$Area3D.monitoring = false
		$Area3D.monitorable = false
		$Area3D.collision_layer = 0
		$Area3D.collision_mask = 0
		$Area3D/CollisionShape3D.disabled = true
	else:
		add_to_group("world_order_bags")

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


func can_be_picked_up() -> bool:
	return not is_carried and not is_queued_for_deletion()


func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not can_be_picked_up():
		return ""

	if player.checkout_mode_active:
		return ""

	if not player.can_pickup_equipment():
		return ""

	return "Pick Up Order #%03d" % order_id


func request_interact(player: CharacterBody3D) -> void:
	if get_interaction_prompt_for_player(player).is_empty():
		return

	player.try_pickup_order_bag(self)


@rpc("authority", "call_remote", "reliable")
func remove_from_world() -> void:
	queue_free()
