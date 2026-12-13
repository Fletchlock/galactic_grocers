extends Node3D

enum ButtonAction {
	PLACE_ORDER,
	CANCEL_ORDER
}

@export var button_action: ButtonAction = ButtonAction.PLACE_ORDER

@export var prompt_height: float = 0.15


# ==================== Interaction ====================


func get_interaction_prompt_for_player(
	player: Node3D
) -> String:
	if player == null:
		return ""

	if DayManager.is_player_punched_out(
		multiplayer.get_unique_id()
	):
		return ""

	if player.has_method("is_holding_equipment"):
		if player.is_holding_equipment():
			return ""

	if StockOrderManager.pending_orders.is_empty():
		return "No Pending Order"

	match button_action:
		ButtonAction.PLACE_ORDER:
			if not StockOrderManager.is_ordering_window_open():
				return "Stock Ordering Closed"

			if (
				StockOrderManager.get_pending_order_cost()
				> StockOrderManager.get_available_cash()
			):
				return "Insufficient Store Cash"

			return "Place Stock Order"

		ButtonAction.CANCEL_ORDER:
			if (
				StockOrderManager.tutorial_mode
				and not StockOrderManager.tutorial_allow_cancellation
			):
				return ""

			return "Cancel Stock Order"

	return ""


func get_interaction_prompt_position(
	collision_shape: CollisionShape3D
) -> Vector3:
	return (
		collision_shape.global_position
		+ Vector3.UP * prompt_height
	)


func request_interact(player: Node3D) -> void:
	if player == null:
		return

	if not player.is_multiplayer_authority():
		return

	if DayManager.is_player_punched_out(
		multiplayer.get_unique_id()
	):
		return

	if player.has_method("is_holding_equipment"):
		if player.is_holding_equipment():
			return

	if StockOrderManager.pending_orders.is_empty():
		return

	match button_action:
		ButtonAction.PLACE_ORDER:
			StockOrderManager.request_place_order()

		ButtonAction.CANCEL_ORDER:
			StockOrderManager.request_cancel_order()
