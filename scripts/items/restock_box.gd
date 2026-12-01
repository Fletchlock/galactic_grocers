
extends Node3D
class_name RestockBox


@export var outline_material: Material

@export_group("Contents")
@export var product_data: ProductData
@export_range(1, 400, 1) var quantity: int = 10

# Empty for ordinary delivery boxes.
var storage_slot_path: NodePath = NodePath("")
var _assigned_storage_slot: RestockBoxSlot = null

@onready var box_mesh: MeshInstance3D = $BoxMesh
@onready var mesh_outline: Node3D = $Area3D/MeshOutline

@onready var box_label_viewport: SubViewport = $BoxLabelViewport
@onready var front_label_mesh: MeshInstance3D = $FrontLabelMesh
@onready var back_label_mesh: MeshInstance3D = $BackLabelMesh

@onready var product_name_label: Label = $BoxLabelViewport/Control/PanelContainer/MarginContainer/VBoxContainer/ProductNameLabel
@onready var quantity_label: Label = $BoxLabelViewport/Control/PanelContainer/MarginContainer/VBoxContainer/QuantityLabel


func _ready() -> void:
	set_physics_process(false)
	_create_outline()
	_setup_label_materials()
	_update_label()

	# Only register actual world boxes.
	if get_parent() != null and get_parent().name == "Deliveries":
		add_to_group("restock_boxes")

		_register_storage_slot()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_assigned_storage_slot):
		set_physics_process(false)
		return

	global_transform = (
		_assigned_storage_slot.box_position.global_transform
	)


func _create_outline() -> void:
	if box_mesh.mesh == null:
		return

	if outline_material == null:
		return

	var outline_instance: MeshInstance3D = MeshInstance3D.new()

	outline_instance.mesh = box_mesh.mesh
	outline_instance.transform = box_mesh.transform
	outline_instance.scale = Vector3(1.02, 1.02, 1.02)
	outline_instance.material_override = outline_material

	mesh_outline.add_child(outline_instance)


func _setup_label_materials() -> void:
	var viewport_texture: Texture2D = box_label_viewport.get_texture()

	var label_material: StandardMaterial3D = StandardMaterial3D.new()
	label_material.albedo_texture = viewport_texture
	label_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	label_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR

	front_label_mesh.material_override = label_material
	back_label_mesh.material_override = label_material


func _update_label() -> void:
	if product_data == null:
		product_name_label.text = "Unassigned Product"
	else:
		product_name_label.text = product_data.display_name

	quantity_label.text = "QTY: %d" % quantity


func _register_storage_slot() -> void:
	if storage_slot_path.is_empty():
		return

	var assigned_slot: RestockBoxSlot = (
		get_node_or_null(storage_slot_path)
		as RestockBoxSlot
	)

	if assigned_slot == null:
		push_warning("Restock box: storage slot not found.")
		return

	if not assigned_slot.is_node_ready():
		_register_storage_slot.call_deferred()
		return

	if not assigned_slot.register_box(self):
		push_warning("Restock box: unable to register storage slot.")
		return

	_assigned_storage_slot = assigned_slot

	global_transform = assigned_slot.box_position.global_transform

	reset_physics_interpolation()

	if assigned_slot.moving_slot:
		set_physics_process(true)


func can_be_picked_up() -> bool:
	if storage_slot_path.is_empty():
		return true

	var assigned_slot: RestockBoxSlot = (
		get_node_or_null(storage_slot_path)
		as RestockBoxSlot
	)

	if assigned_slot == null:
		return true

	return assigned_slot.can_remove_box()


func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not is_instance_valid(player):
		return ""

	if player.get("held_restock_box") != null:
		if not storage_slot_path.is_empty():
			return "Slot Occupied"

		return ""

	if player.has_method("is_holding_equipment"):
		if player.is_holding_equipment():
			return ""

	if not can_be_picked_up():
		return "Remove Box Above First"

	return "Pick Up Restock Box"


func get_interaction_prompt_position(_collision_shape: CollisionShape3D) -> Vector3:
	return global_position + Vector3.UP * 0.25


func request_interact(player: CharacterBody3D) -> void:
	if player == null:
		return

	if not player.has_method("try_pickup_restock_box"):
		return

	if not can_be_picked_up():
		return

	player.try_pickup_restock_box(self)


@rpc("authority", "call_remote", "reliable")
func remove_from_world() -> void:
	queue_free()
