extends CheckoutBase
class_name OnlineOrderCheckout


func _get_checkout_grid() -> CartGrid:
	return $OrderGrid as CartGrid


func can_use_scanner(peer_id: int) -> bool:
	var order_grid: OrderGrid = checkout_grid as OrderGrid

	if order_grid == null:
		return false

	return order_grid.can_use_checkout(peer_id)


func get_interaction_prompt(player: CharacterBody3D) -> String:
	var prompt: String = super.get_interaction_prompt(player)

	if prompt.is_empty():
		return ""

	if player.network_holding_item:
		return ""

	var peer_id: int = player.get_multiplayer_authority()

	if not can_use_scanner(peer_id):
		return ""

	return "Use Online Checkout"
