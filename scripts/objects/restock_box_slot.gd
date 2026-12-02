@tool
extends Node3D
class_name RestockBoxSlot


@export_group("Interaction")
@export var prompt_height: float = 0.1
@export var interaction_distance: float = 2.1
@export var outline_material: Material

@export_group("Stacking")
@export var support_slot: RestockBoxSlot
@export var upper_slot: RestockBoxSlot

@export_group("Movement")
@export var moving_slot: bool = false

@export_group("Editor Preview")
@export var show_preview: bool = true
@export var preview_color: Color = Color(0.2, 0.7, 1.0, 0.25)


@onready var box_position: Marker3D = $BoxPosition
@onready var interaction_area: Area3D = $Area3D
@onready var interaction_shape: CollisionShape3D = $Area3D/CollisionShape3D
@onready var mesh_outline: Node3D = $Area3D/MeshOutline


var stored_box: Node3D = null

var _preview: MeshInstance3D = null
var _last_preview_settings: Array = []


# ============================================================
# INITIALIZATION
# ============================================================


func _ready() -> void:
	set_process(Engine.is_editor_hint())

	if Engine.is_editor_hint():
		return
	
	add_to_group("restock_box_slots")
	
	_create_outline()
	_update_interaction_state()


func _create_outline() -> void:
	mesh_outline.hide()

	if outline_material == null:
		return

	var shape: BoxShape3D = interaction_shape.shape as BoxShape3D

	if shape == null:
		return

	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = shape.size

	var outline: MeshInstance3D = MeshInstance3D.new()
	outline.mesh = mesh
	outline.transform = interaction_shape.transform
	outline.scale = Vector3(1.02, 1.02, 1.02)
	outline.material_override = outline_material

	mesh_outline.add_child(outline)


# ============================================================
# SLOT STATE
# ============================================================


func is_occupied() -> bool:
	return is_instance_valid(stored_box)


func can_store_box() -> bool:
	if is_occupied():
		return false

	if is_instance_valid(support_slot):
		if not support_slot.is_occupied():
			return false

	return true


func can_remove_box() -> bool:
	if not is_occupied():
		return false

	if is_instance_valid(upper_slot):
		if upper_slot.is_occupied():
			return false

	return true


func register_box(box: Node3D) -> bool:
	if not is_instance_valid(box):
		return false

	if is_occupied():
		return false

	stored_box = box

	box.tree_exiting.connect(
		_on_box_removed.bind(box),
		CONNECT_ONE_SHOT
	)

	_update_interaction_state()
	
	if is_instance_valid(upper_slot):
		upper_slot._update_interaction_state()

	return true


func _on_box_removed(box: Node3D) -> void:
	if stored_box != box:
		return

	stored_box = null

	_update_interaction_state()

	if is_instance_valid(upper_slot):
		upper_slot._update_interaction_state()

func _update_interaction_state() -> void:
	interaction_shape.set_deferred(
		"disabled",
		not can_store_box()
	)

	mesh_outline.hide()


# ============================================================
# INTERACTION
# ============================================================


func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not is_instance_valid(player):
		return ""

	if is_occupied():
		return ""

	if player.get("held_restock_box") == null:
		return ""

	if not can_store_box():
		return ""

	return "Place Restock Box"


func get_interaction_prompt_position(
	collision_shape: CollisionShape3D
) -> Vector3:
	return (
		collision_shape.global_position
		+ Vector3.UP * prompt_height
	)


func request_interact(player: CharacterBody3D) -> void:
	if not is_instance_valid(player):
		return

	if not player.is_multiplayer_authority():
		return

	if not can_store_box():
		return

	if player.get("held_restock_box") == null:
		return

	if not player.has_method("request_store_restock_box"):
		return

	player.request_store_restock_box(self)


# ============================================================
# SERVER PLACEMENT
# ============================================================


func server_store_box(
	product_path: String,
	quantity: int
) -> bool:
	if Engine.is_editor_hint():
		return false

	if not multiplayer.is_server():
		return false

	if not can_store_box():
		return false

	return StockOrderManager.spawn_box_in_slot(
		product_path,
		quantity,
		self
	)


# ============================================================
# EDITOR PREVIEW
# ============================================================


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	if not is_instance_valid(interaction_shape):
		return

	var shape: BoxShape3D = interaction_shape.shape as BoxShape3D

	if shape == null:
		_clear_preview()
		return

	var settings: Array = [
		show_preview,
		preview_color,
		shape.size
	]

	if settings == _last_preview_settings:
		return

	_last_preview_settings = settings

	_rebuild_preview(shape.size)


func _rebuild_preview(box_size: Vector3) -> void:
	_clear_preview()

	if not show_preview:
		return

	var material: StandardMaterial3D = StandardMaterial3D.new()

	material.albedo_color = preview_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mesh: BoxMesh = BoxMesh.new()

	mesh.size = box_size
	mesh.material = material

	_preview = MeshInstance3D.new()

	_preview.name = "SlotPreview"
	_preview.mesh = mesh
	_preview.position.y = box_size.y * 0.5

	_preview.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	box_position.add_child(
		_preview,
		false,
		Node.INTERNAL_MODE_BACK
	)


func _clear_preview() -> void:
	var existing_preview: Node = (
		box_position.get_node_or_null("SlotPreview")
	)

	if existing_preview != null:
		box_position.remove_child(existing_preview)
		existing_preview.queue_free()

	_preview = null
