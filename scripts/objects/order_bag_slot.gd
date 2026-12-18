@tool
extends StorageSlot
class_name OrderBagSlot


const ORDER_BAG_SCENE: PackedScene = preload(
	"res://scenes/objects/checkouts/order_bag_closed.tscn"
)


# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	super._ready()

	if Engine.is_editor_hint():
		return

	add_to_group("order_bag_slots")


# ============================================================
# INTERACTION
# ============================================================

func get_interaction_prompt_for_player(
	player: CharacterBody3D
) -> String:
	if not is_instance_valid(player):
		return ""

	if player.held_order_bag == null:
		return ""

	if not can_store_box():
		return ""

	return "Place Order #%03d" % player.network_held_order_bag_id


func request_interact(player: CharacterBody3D) -> void:
	if not is_instance_valid(player):
		return

	if not player.is_multiplayer_authority():
		return

	if get_interaction_prompt_for_player(player).is_empty():
		return

	player.request_store_order_bag(self)


# ============================================================
# SERVER PLACEMENT
# ============================================================

func server_store_order_bag(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	if not can_store_box():
		return false

	if not _place_order_bag(order_id):
		return false

	sync_stored_order_bag.rpc(order_id)

	return true


@rpc("authority", "call_remote", "reliable")
func sync_stored_order_bag(order_id: int) -> void:
	_place_order_bag(order_id)


func _place_order_bag(order_id: int) -> bool:
	if order_id < 0 or not can_store_box():
		return false

	var bag: OrderBagClosed = (
		ORDER_BAG_SCENE.instantiate() as OrderBagClosed
	)

	if bag == null:
		return false

	bag.name = "StoredOrderBag_%d" % order_id
	bag.order_id = order_id

	box_position.add_child(bag)

	bag.transform = Transform3D.IDENTITY
	bag.reset_physics_interpolation()

	if not register_box(bag):
		bag.queue_free()
		return false

	return true
