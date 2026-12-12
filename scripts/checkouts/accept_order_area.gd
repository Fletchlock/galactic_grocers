extends Area3D
class_name AcceptOrderArea


@export_group("Interaction Area")
@export var interaction_top_padding: float = 0.0
@export var allow_orders: bool = true


func get_interaction_prompt(player: CharacterBody3D) -> String:
	if not _can_accept_order(player):
		return ""

	return "[E] Accept Order"


func _can_accept_order(player: CharacterBody3D) -> bool:
	if not is_instance_valid(player):
		return false

	if not allow_orders:
		return false

	if player.network_holding_item:
		return false

	var peer_id: int = player.get_multiplayer_authority()

	if OrderManager.get_player_order(peer_id) != null:
		return false

	if OrderManager.get_available_order() == null:
		return false

	return true


func get_interaction_prompt_position(
	collision_shape: CollisionShape3D
) -> Vector3:
	var box_shape: BoxShape3D = collision_shape.shape as BoxShape3D

	if box_shape == null:
		return collision_shape.global_position

	return (
		collision_shape.global_position
		+ Vector3.UP * (
			box_shape.size.y * 0.5
			+ interaction_top_padding
		)
	)


func interact(player: CharacterBody3D) -> void:
	if not _can_accept_order(player):
		return

	if multiplayer.is_server():
		OrderManager.accept_order(player)
	else:
		request_accept_order.rpc_id(
			1,
			player.get_path()
		)


@rpc("any_peer", "call_remote", "reliable")
func request_accept_order(player_path: NodePath) -> void:
	if not multiplayer.is_server():
		return

	var requesting_peer_id: int = multiplayer.get_remote_sender_id()

	var player: CharacterBody3D = get_node_or_null(
		player_path
	) as CharacterBody3D

	if player == null:
		return

	if player.get_multiplayer_authority() != requesting_peer_id:
		return

	if not _can_accept_order(player):
		return

	OrderManager.accept_order(player)
