@tool
extends Node3D
class_name RestockBoxStorage


@export_group("Storage")
@export var storage_name: String = "Stock Shelf"
@export var box_size: Vector3 = Vector3(0.6, 0.5, 0.5)
@export var prompt_height: float = 0.25
@export var interaction_distance: float = 3.0

@export_group("Editor Preview")
@export var show_preview: bool = true
@export var preview_color: Color = Color(0.2, 0.7, 1.0, 0.25)


@onready var box_slots: Node3D = $BoxSlots
@onready var interaction_shape: CollisionShape3D = $Area3D/CollisionShape3D


var _preview: MultiMeshInstance3D = null
var _last_preview_settings: Array = []


# ============================================================
# INITIALIZATION
# ============================================================


func _ready() -> void:
	set_process(Engine.is_editor_hint())


# ============================================================
# STORAGE SLOTS
# ============================================================


func get_slots() -> Array[Marker3D]:
	var slots: Array[Marker3D] = []

	for child: Node in box_slots.get_children():
		if child is Marker3D:
			slots.append(child as Marker3D)

	return slots


func get_capacity() -> int:
	return get_slots().size()


func get_free_slot() -> Marker3D:
	for slot: Marker3D in get_slots():
		if not is_slot_occupied(slot):
			return slot

	return null


func get_occupied_count() -> int:
	var occupied_count: int = 0

	for slot: Marker3D in get_slots():
		if is_slot_occupied(slot):
			occupied_count += 1

	return occupied_count


func is_slot_occupied(slot: Marker3D) -> bool:
	var inverse_slot: Transform3D = (
		slot.global_transform.affine_inverse()
	)

	var slot_bounds: AABB = AABB(
		Vector3(
			-box_size.x * 0.5,
			0.0,
			-box_size.z * 0.5
		),
		box_size
	)

	# Avoid detecting adjacent boxes due to rounding.
	slot_bounds = slot_bounds.grow(-0.001)

	for node: Node in get_tree().get_nodes_in_group(
		"restock_boxes"
	):
		var box: RestockBox = node as RestockBox

		if not is_instance_valid(box):
			continue

		if box.is_queued_for_deletion():
			continue

		var collision: CollisionShape3D = (
			box.get_node_or_null("Area3D/CollisionShape3D")
			as CollisionShape3D
		)

		if collision == null:
			continue

		var shape: BoxShape3D = (
			collision.shape as BoxShape3D
		)

		if shape == null:
			continue

		var local_transform: Transform3D = (
			inverse_slot * collision.global_transform
		)

		var box_bounds: AABB = AABB(
			-shape.size * 0.5,
			shape.size
		)

		box_bounds = local_transform * box_bounds

		if slot_bounds.intersects(box_bounds):
			return true

	return false


# ============================================================
# INTERACTION
# ============================================================


func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not is_instance_valid(player):
		return ""

	if player.get("held_restock_box") == null:
		return ""

	if get_free_slot() == null:
		return "%s Full" % storage_name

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

	if player.get("held_restock_box") == null:
		return

	if get_free_slot() == null:
		return

	if not player.has_method("request_store_restock_box"):
		return

	player.request_store_restock_box(self)


# ============================================================
# SERVER STORAGE
# ============================================================


func server_store_box(
	product_path: String,
	quantity: int
) -> bool:
	if Engine.is_editor_hint():
		return false

	if not multiplayer.is_server():
		return false

	if product_path.is_empty() or quantity <= 0:
		return false

	var slot: Marker3D = get_free_slot()

	if slot == null:
		return false

	return StockOrderManager.spawn_world_restock_box(
		product_path,
		quantity,
		slot.global_transform
	)


# ============================================================
# EDITOR PREVIEW
# ============================================================


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	var settings: Array = [
		show_preview,
		preview_color,
		box_size
	]

	for slot: Marker3D in get_slots():
		settings.append(slot.transform)

	if settings == _last_preview_settings:
		return

	_last_preview_settings = settings

	_rebuild_preview()


func _rebuild_preview() -> void:
	if not Engine.is_editor_hint():
		return

	_clear_preview()

	if not show_preview:
		return

	var slots: Array[Marker3D] = get_slots()

	if slots.is_empty():
		return

	var material: StandardMaterial3D = StandardMaterial3D.new()

	material.albedo_color = preview_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mesh: BoxMesh = BoxMesh.new()

	mesh.size = box_size
	mesh.material = material

	var multimesh: MultiMesh = MultiMesh.new()

	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = slots.size()

	for index: int in range(slots.size()):
		var slot_transform: Transform3D = (
			slots[index].transform
			* Transform3D(
				Basis.IDENTITY,
				Vector3.UP * box_size.y * 0.5
			)
		)

		multimesh.set_instance_transform(
			index,
			slot_transform
		)

	_preview = MultiMeshInstance3D.new()

	_preview.name = "StorageSlotPreview"
	_preview.multimesh = multimesh

	_preview.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	box_slots.add_child(
		_preview,
		false,
		Node.INTERNAL_MODE_BACK
	)


func _clear_preview() -> void:
	var existing_preview: Node = (
		box_slots.get_node_or_null("StorageSlotPreview")
	)

	if existing_preview != null:
		box_slots.remove_child(existing_preview)
		existing_preview.queue_free()

	_preview = null
