@tool
extends StorageSlot
class_name RestockBoxSlot


@export_group("Stacking")
@export var support_slot: RestockBoxSlot
@export var upper_slot: RestockBoxSlot

@export_group("Movement")
@export var moving_slot: bool = false


# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	super._ready()

	if Engine.is_editor_hint():
		return

	add_to_group("restock_box_slots")


# ============================================================
# STACKING
# ============================================================

func can_store_box() -> bool:
	if not super.can_store_box():
		return false

	if is_instance_valid(support_slot):
		if not support_slot.is_occupied():
			return false

	return true


func can_remove_box() -> bool:
	if not super.can_remove_box():
		return false

	if is_instance_valid(upper_slot):
		if upper_slot.is_occupied():
			return false

	return true


func _on_occupancy_changed() -> void:
	if is_instance_valid(upper_slot):
		upper_slot._update_interaction_state()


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
