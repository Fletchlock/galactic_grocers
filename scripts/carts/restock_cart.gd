extends "res://scripts/carts/push_cart.gd"
class_name RestockCart


func _ready() -> void:
	add_to_group("restock_carts")


# ============================================================
# INTERACTION PROMPT
# ============================================================


func get_interaction_prompt(player: CharacterBody3D) -> String:
	if not is_instance_valid(player):
		return ""

	if player.is_holding_equipment():
		return ""

	if is_being_pushed:
		if get_multiplayer_authority() == multiplayer.get_unique_id():
			return "Release Restock Cart"

		return "Restock Cart In Use"

	return "Grab Restock Cart"


# ============================================================
# CHECKOUT OVERRIDE
# ============================================================


func _try_unload_at_online_checkout(_peer_id: int) -> void:
	# Restock carts do not carry online order products.
	pass
