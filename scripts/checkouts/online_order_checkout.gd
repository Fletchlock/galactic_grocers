extends CheckoutBase
class_name OnlineOrderCheckout


const CLOSED_BAG_SCENE: PackedScene = preload(
	"res://scenes/objects//checkouts/order_bag_closed.tscn"
)

# ============================================================
# NODE REFERENCES
# ============================================================

@onready var order_grid: OrderGrid = $OrderGrid

@onready var order_scanner_beep_player: AudioStreamPlayer3D = (
	$ScanArea/OrderScannerBeepPlayer
)

@onready var scanner_flash: ScannerFlash = $ScannerFlash

@onready var checkout_finished_player: AudioStreamPlayer3D = (
	$CheckoutFinishedPlayer
)

@onready var checkout_display: OnlineCheckoutDisplay = (
	$CheckoutViewport/OnlineCheckoutUI
)

@onready var closed_bag_spawn: Marker3D = $ClosedBagSpawn

var closed_order_bag: OrderBagClosed = null

# ============================================================
# INITIALIZATION
# ============================================================

func _ready() -> void:
	super._ready()


func _get_checkout_grid() -> CartGrid:
	return $OrderGrid as CartGrid


# ============================================================
# CHECKOUT ACCESS
# ============================================================

func can_use_scanner(peer_id: int) -> bool:
	if is_instance_valid(closed_order_bag):
		return false

	if not is_instance_valid(order_grid):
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


func _server_request_scanner_access(
	player: CharacterBody3D,
	peer_id: int
) -> void:
	super._server_request_scanner_access(player, peer_id)

	if scanner_user_peer_id == peer_id:
		set_bag_visible.rpc(true)


# ============================================================
# PRODUCT SCANNING
# ============================================================

func is_checkout_product(player: CharacterBody3D) -> bool:
	if player == null:
		return false

	return player.held_item_origin == player.ItemOrigin.ORDER_GRID


func record_product_scan(
	player: CharacterBody3D,
	product: ProductData
) -> bool:
	if not multiplayer.is_server():
		return false

	var peer_id: int = player.get_multiplayer_authority()

	var order: OrderData = order_grid.get_checkout_order(peer_id)

	if order == null or not order.checkout_started:
		return false

	var scan_successful: bool = false

	if order_grid.has_drone_checkout():
		scan_successful = OrderManager.record_drone_checkout_scan(
			order.order_id,
			product
		)
	else:
		scan_successful = OrderManager.record_checkout_scan(
			peer_id,
			product
		)

	if not scan_successful:
		return false

	_play_scanner_beep.rpc()

	return true


# ============================================================
# PRODUCT BAGGING
# ============================================================

func notify_product_bagged(player: CharacterBody3D) -> void:
	if not multiplayer.is_server():
		return

	if player == null:
		return

	super.notify_product_bagged(player)

	refresh_finish_state()


func refresh_finish_state() -> void:
	if not multiplayer.is_server():
		return

	var is_ready: bool = false

	if scanner_user_peer_id > 0:
		var order: OrderData = order_grid.get_checkout_order(
			scanner_user_peer_id
		)

		if order != null and order.checkout_started:
			is_ready = (
				not order_grid.has_items()
				and not order_grid.drone_delivery_in_progress
				and bag_grid.cart_items.size()
					== _get_scanned_item_count(order)
				and bag_grid.has_items()
			)

	if checkout_ready_to_finish != is_ready:
		sync_checkout_ready_to_finish.rpc(is_ready)


func _get_scanned_item_count(order: OrderData) -> int:
	var count: int = 0

	for quantity in order.scanned_items.values():
		count += int(quantity)

	return count


# ============================================================
# FINISH CHECKOUT
# ============================================================

func _server_finish_checkout(player: CharacterBody3D) -> void:
	if not multiplayer.is_server():
		return

	if not can_finish_checkout(player):
		return

	var peer_id: int = player.get_multiplayer_authority()

	var order: OrderData = order_grid.get_checkout_order(peer_id)

	if order == null or not order.checkout_started:
		return

	if order_grid.drone_delivery_in_progress:
		return

	if bag_grid.cart_items.size() != _get_scanned_item_count(order):
		return

	var order_id: int = order.order_id
	var is_drone_order: bool = order_grid.has_drone_checkout()
	var finished: bool = false

	if is_drone_order:
		finished = OrderManager.finish_drone_checkout(order_id)
	else:
		finished = OrderManager.finish_order_checkout(peer_id)

	if not finished:
		return

	sync_checkout_ready_to_finish.rpc(false)

	checkout_display.show_finished_order.rpc(order_id)

	_finalize_order_bag(order_id)

	if is_drone_order:
		order_grid.release_drone_checkout()
	else:
		order_grid.release_checkout()

	_play_checkout_finished.rpc()

	print("ONLINE CHECKOUT: Finished order #", order_id)


func _finalize_order_bag(order_id: int) -> void:
	_clear_grid(bag_grid)
	_sync_grid_to_clients(bag_grid)

	bag_grid.order_owner_peer_id = 0

	set_bag_visible.rpc(false)

	if order_id >= 0:
		_spawn_closed_order_bag.rpc(order_id)


func clear_cancelled_order_bag() -> void:
	if not multiplayer.is_server():
		return

	sync_checkout_ready_to_finish.rpc(false)

	_finalize_order_bag(-1)

	for node: Node in get_tree().get_nodes_in_group("player"):
		var player: CharacterBody3D = node as CharacterBody3D

		if player == null:
			continue

		if player.get_multiplayer_authority() != scanner_user_peer_id:
			continue

		super.notify_product_bagged(player)
		break


@rpc("authority", "call_local", "reliable")
func _spawn_closed_order_bag(order_id: int) -> void:
	if is_instance_valid(closed_order_bag):
		return

	closed_order_bag = CLOSED_BAG_SCENE.instantiate() as OrderBagClosed
	closed_order_bag.order_id = order_id
	closed_order_bag.transform = closed_bag_spawn.transform
	closed_order_bag.name = "ClosedOrderBag_%d" % order_id
	
	add_child(closed_order_bag)


# ============================================================
# AUDIO AND VISUAL FEEDBACK
# ============================================================

@rpc("authority", "call_local", "reliable")
func _play_scanner_beep() -> void:
	if is_instance_valid(order_scanner_beep_player):
		order_scanner_beep_player.pitch_scale = randf_range(
			1.0,
			1.05
		)

		order_scanner_beep_player.play()

	scanner_flash.flash()


@rpc("authority", "call_local", "reliable")
func _play_checkout_finished() -> void:
	checkout_finished_player.play()
