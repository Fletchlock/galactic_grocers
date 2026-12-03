@tool
extends Node3D
class_name DeliveryCargoArea

@export_group("Delivery Control")
@export var available: bool = true

@export_group("Cargo Grid")
@export_range(1, 20, 1) var grid_columns: int = 3
@export_range(1, 20, 1) var grid_rows: int = 3
@export_range(1, 10, 1) var stack_height: int = 2

@export_group("Box Dimensions")
@export var box_size: Vector3 = Vector3(0.6, 0.5, 0.5)
@export var box_spacing: Vector3 = Vector3(0.02, 0.02, 0.02)

@export_group("Editor Preview")
@export var show_preview: bool = true
@export var preview_color: Color = Color(0.2, 0.7, 1.0, 0.25)

var _preview: MultiMeshInstance3D = null
var _last_preview_settings: Array = []

@onready var spawn_origin: Marker3D = $SpawnOrigin


# ==================== Delivery Control ====================


func set_available(value: bool) -> void:
	available = value


func is_available() -> bool:
	return available


# ==================== Grid ====================


func get_capacity() -> int:
	return grid_columns * grid_rows * stack_height


func get_cargo_dimensions() -> Vector3:
	return Vector3(
		grid_columns * box_size.x
		+ (grid_columns - 1) * box_spacing.x,

		stack_height * box_size.y
		+ (stack_height - 1) * box_spacing.y,

		grid_rows * box_size.z
		+ (grid_rows - 1) * box_spacing.z
	)


func get_slot_transform(index: int) -> Transform3D:
	var boxes_per_layer: int = grid_columns * grid_rows

	var layer: int = floori(
		float(index) / float(boxes_per_layer)
	)

	var layer_index: int = index % boxes_per_layer

	var column: int = layer_index % grid_columns

	var row: int = floori(
		float(layer_index) / float(grid_columns)
	)

	var offset: Vector3 = Vector3(
		float(column) * (box_size.x + box_spacing.x),
		float(layer) * (box_size.y + box_spacing.y),
		float(row) * (box_size.z + box_spacing.z)
	)

	return (
		spawn_origin.global_transform
		* Transform3D(Basis.IDENTITY, offset)
	)


# ==================== Occupancy ====================


func get_free_slot_index(deliveries: Node3D) -> int:
	if not is_available():
		return -1

	for index: int in range(get_capacity()):
		if not is_slot_occupied(index, deliveries):
			return index

	return -1


func is_slot_occupied(
	index: int,
	deliveries: Node3D
) -> bool:
	var slot_transform: Transform3D = get_slot_transform(index)

	var inverse_origin: Transform3D = (
		spawn_origin.global_transform.affine_inverse()
	)

	var local_slot_transform: Transform3D = (
		inverse_origin * slot_transform
	)

	var slot_bounds: AABB = AABB(
		local_slot_transform.origin
		+ Vector3(-box_size.x * 0.5, 0.0, -box_size.z * 0.5),
		box_size
	)

	# Allow for minor floating-point differences.
	slot_bounds = slot_bounds.grow(-0.001)

	for child: Node in deliveries.get_children():
		if not child is RestockBox:
			continue

		var box: RestockBox = child as RestockBox

		if box.is_queued_for_deletion():
			continue

		var collision: CollisionShape3D = (
			box.get_node_or_null("Area3D/CollisionShape3D")
			as CollisionShape3D
		)

		if collision == null:
			continue

		var shape: BoxShape3D = collision.shape as BoxShape3D

		if shape == null:
			continue

		var local_box_transform: Transform3D = (
			inverse_origin * collision.global_transform
		)

		var box_bounds: AABB = AABB(
			-shape.size * 0.5,
			shape.size
		)

		box_bounds = local_box_transform * box_bounds

		if slot_bounds.intersects(box_bounds):
			return true

	return false


# ==================== Editor Preview ====================


func _ready() -> void:
	set_process(Engine.is_editor_hint())

	if Engine.is_editor_hint():
		return

	add_to_group("delivery_cargo_area")


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return

	var settings: Array = [
		grid_columns,
		grid_rows,
		stack_height,
		box_size,
		box_spacing,
		show_preview,
		preview_color
	]

	if settings == _last_preview_settings:
		return

	_last_preview_settings = settings

	_rebuild_preview()


func _rebuild_preview() -> void:
	if not Engine.is_editor_hint():
		return

	if not is_instance_valid(spawn_origin):
		return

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

	var multimesh: MultiMesh = MultiMesh.new()

	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = get_capacity()

	for index: int in range(get_capacity()):
		var slot_transform: Transform3D = (
			spawn_origin.global_transform.affine_inverse()
			* get_slot_transform(index)
		)

		# The actual restock box origin is at its base.
		# BoxMesh has its origin in the centre.
		slot_transform.origin.y += box_size.y * 0.5

		multimesh.set_instance_transform(
			index,
			slot_transform
		)

	_preview = MultiMeshInstance3D.new()
	_preview.name = "CargoGridPreview"
	_preview.multimesh = multimesh

	_preview.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)

	spawn_origin.add_child(
		_preview,
		false,
		Node.INTERNAL_MODE_BACK
	)


func _clear_preview() -> void:
	var existing_preview: Node = (
		spawn_origin.get_node_or_null("CargoGridPreview")
	)

	if existing_preview != null:
		spawn_origin.remove_child(existing_preview)
		existing_preview.queue_free()

	_preview = null
