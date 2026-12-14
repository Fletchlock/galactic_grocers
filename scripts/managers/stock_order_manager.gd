
extends Node

signal pending_order_updated(pending_orders: Dictionary)
signal placed_orders_updated
signal stock_order_result(success: bool, message: String)
signal available_cash_updated

# Product resource path -> quantity requested.
var pending_orders: Dictionary = {}

# Starter stock awaiting available cargo space.
var waiting_starter_stock: Dictionary = {}

# Preserves the order in which products were added.
var pending_order_paths: Array[String] = []

# Placed stock orders awaiting delivery.
var placed_orders: Array[Dictionary] = []

var next_order_id: int = 1


# Tutorial state
var tutorial_mode: bool = false
var tutorial_allow_ordering: bool = false
var tutorial_allow_submission: bool = false

var _saved_pending_orders: Dictionary = {}
var _saved_pending_order_paths: Array[String] = []
var _saved_placed_orders: Array[Dictionary] = []
var _saved_waiting_starter_stock: Dictionary = {}
var _saved_next_order_id: int = 1
var tutorial_cash: float = 0.0
var tutorial_allow_cancellation: bool = false

# Ordering hours.
const ORDER_OPEN_HOUR: int = 7
const ORDER_CLOSE_HOUR: int = 22

# Delivery scheduling.
const ORDER_CUTOFF_HOUR: int = 12

const EVENING_DELIVERY_START: int = 18
const EVENING_DELIVERY_END: int = 19

const MORNING_DELIVERY_START: int = 8
const MORNING_DELIVERY_END: int = 9

const RESTOCK_BOX_SCENE: PackedScene = preload(
	"res://scenes/items/restock_box.tscn"
)
const DELIVERY_BOX_CAPACITY: int = 400


func _ready() -> void:
	print(
		"STOCK MANAGER READY: instance_id=",
		get_instance_id(),
		" | path=",
		get_path()
	)
	if not DayManager.clock_updated.is_connected(_on_clock_updated):
		DayManager.clock_updated.connect(_on_clock_updated)
	
	get_tree().node_added.connect(_on_node_added)


func has_due_deliveries() -> bool:
	if tutorial_mode:
		return false

	if not waiting_starter_stock.is_empty():
		return true

	var current_time: int = (
		DayManager.current_day * 1440
		+ DayManager.current_hour * 60
		+ DayManager.current_minute
	)

	for order: Dictionary in placed_orders:
		var delivery_time: int = (
			int(order["delivery_day"]) * 1440
			+ int(order["delivery_hour"]) * 60
			+ int(order["delivery_minute"])
		)

		if current_time >= delivery_time:
			var remaining: Dictionary = order["remaining_products"]

			if not remaining.is_empty():
				return true

	return false


func process_due_deliveries() -> void:
	if not multiplayer.is_server():
		return

	_on_clock_updated(
		DayManager.current_day,
		DayManager.current_hour,
		DayManager.current_minute
	)


func is_product_available_for_order(product_path: String) -> bool:
	for node: Node in get_tree().get_nodes_in_group(
		"product_displays"
	):
		if not is_instance_valid(node):
			continue

		var product: ProductData = node.get("product_data") as ProductData

		if product == null:
			continue

		if product.resource_path != product_path:
			continue

		if bool(node.get("is_unlocked")):
			return true

	return false


func set_pending_quantity(
		product_path: String,
		quantity: int
	) -> void:
	if not multiplayer.is_server():
		return
	
	if not is_ordering_window_open():
		return
	
	if product_path.is_empty():
		return
		
	if not is_product_available_for_order(product_path):
		return
		
	if quantity < 0 or quantity > 400:
		return

	if quantity > 0 and quantity < 10:
		return

	if not ResourceLoader.exists(product_path):
		return

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return

	if quantity == 0:
		pending_orders.erase(product_path)
		pending_order_paths.erase(product_path)
	else:
		if not pending_orders.has(product_path):
			pending_order_paths.append(product_path)

		pending_orders[product_path] = quantity
		
		print(
			"ORDER SUBMITTED: paths=",
			pending_order_paths,
			" | pending=",
			pending_orders
		)

	_sync_pending_orders.rpc(pending_orders, pending_order_paths)


@rpc("any_peer", "call_remote", "reliable")
func request_set_pending_quantity(
	product_path: String,
	quantity: int
) -> void:
	if not multiplayer.is_server():
		return

	set_pending_quantity(product_path, quantity)


func get_pending_quantity(product_path: String) -> int:
	return int(pending_orders.get(product_path, 0))


func _get_deliveries() -> Node3D:
	var game: Node = get_tree().root.get_node_or_null(
		"Main/Game"
	)

	if game == null:
		return null

	for level: Node in game.get_children():
		var deliveries: Node3D = (
			level.get_node_or_null("Deliveries") as Node3D
		)

		if deliveries != null:
			return deliveries

	return null


func _get_delivery_cargo_area() -> DeliveryCargoArea:
	for node: Node in get_tree().get_nodes_in_group(
		"delivery_cargo_area"
	):
		var cargo_area: DeliveryCargoArea = (
			node as DeliveryCargoArea
		)

		if cargo_area == null:
			continue

		if cargo_area.is_available():
			return cargo_area

	return null


func get_pending_order_cost() -> float:
	var total_cost: float = 0.0

	for product_path: String in pending_orders:
		var quantity: int = int(
			pending_orders[product_path]
		)

		var product: ProductData = load(product_path) as ProductData

		if product == null:
			continue

		total_cost += product.reorder_cost * quantity

	return total_cost


func get_current_window_order_index() -> int:
	var current_day: int = DayManager.current_day
	var morning_window: bool = (
		DayManager.current_hour < ORDER_CUTOFF_HOUR
	)

	for index: int in range(placed_orders.size()):
		var order: Dictionary = placed_orders[index]

		if int(order["placed_day"]) != current_day:
			continue

		var order_morning_window: bool = (
			int(order["placed_hour"]) < ORDER_CUTOFF_HOUR
		)

		if morning_window == order_morning_window:
			return index

	return -1


func is_ordering_window_open() -> bool:
	if tutorial_mode:
		return tutorial_allow_ordering

	return (
		DayManager.clock_running
		and DayManager.current_hour >= ORDER_OPEN_HOUR
		and DayManager.current_hour < ORDER_CLOSE_HOUR
	)


func _calculate_delivery_time() -> Dictionary:
	var delivery_day: int = DayManager.current_day
	var delivery_minutes: int = 0

	if DayManager.current_hour < ORDER_CUTOFF_HOUR:
		delivery_minutes = randi_range(
			EVENING_DELIVERY_START * 60,
			EVENING_DELIVERY_END * 60 - 1
		)
	else:
		delivery_day += 1

		delivery_minutes = randi_range(
			MORNING_DELIVERY_START * 60,
			MORNING_DELIVERY_END * 60 - 1
		)

	return {
		"day": delivery_day,
		"hour": floori(float(delivery_minutes) / 60.0),
		"minute": delivery_minutes % 60
	}


func _on_clock_updated(
	day: int,
	hour: int,
	minute: int
) -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	if not DayManager.clock_running:
		return

	var current_time: int = (
		day * 1440
		+ hour * 60
		+ minute
	)

	var orders_changed: bool = false
	var index: int = 0

	while index < placed_orders.size():
		var order: Dictionary = placed_orders[index]

		var delivery_time: int = (
			int(order["delivery_day"]) * 1440
			+ int(order["delivery_hour"]) * 60
			+ int(order["delivery_minute"])
		)

		if current_time < delivery_time:
			index += 1
			continue

		var previous_remaining: Dictionary = (
			order["remaining_products"].duplicate(true)
		)

		var delivered: bool = _spawn_delivery(order)

		if delivered:
			print(
				"STOCK ORDER DELIVERED: #",
				order["id"]
			)

			placed_orders.remove_at(index)
			orders_changed = true
			continue

		if previous_remaining != order["remaining_products"]:
			orders_changed = true

		index += 1

	if orders_changed:
		_sync_placed_orders.rpc(placed_orders)

	_process_waiting_starter_stock()


func place_pending_order() -> bool:
	if not multiplayer.is_server():
		return false

	if tutorial_mode and not tutorial_allow_submission:
		return false

	if not is_ordering_window_open():
		return false

	if pending_orders.is_empty():
		return false

	# Validate every product before purchasing.
	for product_path: String in pending_orders:
		if not ResourceLoader.exists(product_path):
			return false

		if not is_product_available_for_order(product_path):
			return false

		var product: ProductData = load(product_path) as ProductData

		if product == null:
			return false

		if product.reorder_cost <= 0.0:
			return false

		var quantity: int = int(pending_orders[product_path])

		if quantity < 10 or quantity > 400:
			return false

	var total_cost: float = get_pending_order_cost()

	if total_cost <= 0.0:
		return false

	if not _spend_order_cash(total_cost):
		return false

	# Look for an existing order in this ordering window.
	var existing_index: int = get_current_window_order_index()

	if existing_index >= 0:
		_add_to_placed_order(existing_index, total_cost)
	else:
		_create_placed_order(total_cost)

	pending_orders.clear()
	pending_order_paths.clear()

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)

	return true


func _create_placed_order(total_cost: float) -> void:
	var delivery_time: Dictionary = _calculate_delivery_time()

	var order: Dictionary = {
		"id": next_order_id,
		"products": pending_orders.duplicate(true),
		"remaining_products": pending_orders.duplicate(true),
		"total_cost": total_cost,

		"placed_day": DayManager.current_day,
		"placed_hour": DayManager.current_hour,
		"placed_minute": DayManager.current_minute,

		"delivery_day": delivery_time["day"],
		"delivery_hour": delivery_time["hour"],
		"delivery_minute": delivery_time["minute"]
	}

	placed_orders.append(order)

	next_order_id += 1

	print("STOCK ORDER PLACED: ", order)


func _add_to_placed_order(
	index: int,
	additional_cost: float
) -> void:
	var order: Dictionary = placed_orders[index]

	var products: Dictionary = order["products"]
	var remaining_products: Dictionary = order["remaining_products"]

	for product_path: String in pending_orders:
		var additional_quantity: int = int(
			pending_orders[product_path]
		)

		products[product_path] = (
			int(products.get(product_path, 0))
			+ additional_quantity
		)

		remaining_products[product_path] = (
			int(remaining_products.get(product_path, 0))
			+ additional_quantity
		)

	order["total_cost"] = (
		float(order["total_cost"]) + additional_cost
	)

	placed_orders[index] = order

	print(
		"STOCK ORDER UPDATED: #",
		order["id"],
		" | Products: ",
		products
	)


func request_place_order() -> void:
	if multiplayer.is_server():
		_server_place_order(1)
	else:
		_request_place_order.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_place_order() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_server_place_order(peer_id)


func _server_place_order(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if DayManager.is_player_punched_out(peer_id):
		return

	var adding_to_order: bool = (
		get_current_window_order_index() >= 0
	)

	var success: bool = place_pending_order()

	var message: String = (
		"Stock order updated"
		if adding_to_order
		else "Stock order placed"
	)

	if not success:
		message = "Unable to place stock order"

		if pending_orders.is_empty():
			message = "No pending stock order"
		elif not is_ordering_window_open():
			message = "Stock ordering is closed"
		elif get_pending_order_cost() > get_available_cash():
			message = "Insufficient store cash"

	_send_order_result(peer_id, success, message)


func request_cancel_order() -> void:
	if multiplayer.is_server():
		_server_cancel_order(1)
	else:
		_request_cancel_order.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_cancel_order() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_server_cancel_order(peer_id)


func _server_cancel_order(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if tutorial_mode and not tutorial_allow_cancellation:
		return

	if DayManager.is_player_punched_out(peer_id):
		return

	if pending_orders.is_empty():
		return

	pending_orders.clear()
	pending_order_paths.clear()

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_send_order_result(
		peer_id,
		true,
		"Stock order cancelled"
	)


func _send_order_result(
	peer_id: int,
	success: bool,
	message: String
) -> void:
	if peer_id == 1:
		_receive_order_result(success, message)
	else:
		_receive_order_result.rpc_id(
			peer_id,
			success,
			message
		)


@rpc("authority", "call_remote", "reliable")
func _receive_order_result(
	success: bool,
	message: String
) -> void:
	stock_order_result.emit(success, message)


@rpc("authority", "call_local", "reliable")
func _sync_pending_orders(data: Dictionary, order_paths: Array) -> void:
	var paths_copy: Array = order_paths.duplicate()

	pending_orders = data.duplicate(true)

	pending_order_paths.clear()
	for product_path in paths_copy:
		pending_order_paths.append(str(product_path))

	pending_order_updated.emit(pending_orders)


@rpc("authority", "call_local", "reliable")
func _sync_placed_orders(data: Array) -> void:
	var orders_copy: Array = data.duplicate(true)

	placed_orders.clear()

	for order: Dictionary in orders_copy:
		placed_orders.append(order)

	placed_orders_updated.emit()


func request_stock_order_state() -> void:
	if multiplayer.is_server():
		return

	_request_stock_order_state.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_stock_order_state() -> void:
	if not multiplayer.is_server():
		return

	var peer_id: int = multiplayer.get_remote_sender_id()

	_sync_pending_orders.rpc_id(
		peer_id,
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc_id(
		peer_id,
		placed_orders
	)


func _spawn_delivery(order: Dictionary) -> bool:
	if not multiplayer.is_server():
		return false

	var deliveries: Node3D = _get_deliveries()

	if deliveries == null:
		return false

	var cargo_area: DeliveryCargoArea = _get_delivery_cargo_area()

	var spawner: MultiplayerSpawner = (
		deliveries.get_node_or_null("MultiplayerSpawner")
		as MultiplayerSpawner
	)

	if cargo_area == null or spawner == null:
		return false

	var remaining_products: Dictionary = (
		order["remaining_products"]
	)

	for product_path: String in remaining_products.keys():
		var remaining_quantity: int = int(
			remaining_products[product_path]
		)

		while remaining_quantity > 0:
			var box_quantity: int = mini(
				remaining_quantity,
				DELIVERY_BOX_CAPACITY
			)

			if not _spawn_box_in_cargo(
				deliveries,
				cargo_area,
				spawner,
				product_path,
				box_quantity
			):
				return false

			remaining_quantity -= box_quantity

			remaining_products[product_path] = (
				remaining_quantity
			)

		remaining_products.erase(product_path)

	return remaining_products.is_empty()


func _spawn_box_in_cargo(
	deliveries: Node3D,
	cargo_area: DeliveryCargoArea,
	spawner: MultiplayerSpawner,
	product_path: String,
	quantity: int
) -> bool:
	if not multiplayer.is_server():
		return false

	var slot_index: int = cargo_area.get_free_slot_index(
		deliveries
	)

	if slot_index < 0:
		return false

	var global_box_transform: Transform3D = (
		cargo_area.get_slot_transform(slot_index)
	)

	var local_box_transform: Transform3D = (
		deliveries.global_transform.affine_inverse()
		* global_box_transform
	)

	var spawned_box: Node = spawner.spawn({
		"product_path": product_path,
		"quantity": quantity,
		"position": local_box_transform.origin,
		"rotation": local_box_transform.basis.get_euler()
	})

	return spawned_box != null


func spawn_box_in_slot(
	product_path: String,
	quantity: int,
	slot: RestockBoxSlot
) -> bool:
	if not multiplayer.is_server():
		return false

	if not is_instance_valid(slot):
		return false

	if not slot.is_node_ready():
		return false

	if slot.is_occupied():
		return false

	if quantity <= 0 or quantity > DELIVERY_BOX_CAPACITY:
		return false

	if not ResourceLoader.exists(product_path):
		return false

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return false

	var deliveries: Node3D = _get_deliveries()

	if deliveries == null:
		return false

	var spawner: MultiplayerSpawner = (
		deliveries.get_node_or_null("MultiplayerSpawner")
		as MultiplayerSpawner
	)

	if spawner == null:
		return false

	var local_box_transform: Transform3D = (
		deliveries.global_transform.affine_inverse()
		* slot.box_position.global_transform
	)

	var spawned_box: Node = spawner.spawn({
		"product_path": product_path,
		"quantity": quantity,
		"position": local_box_transform.origin,
		"rotation": local_box_transform.basis.get_euler(),
		"storage_slot_path": str(slot.get_path())
	})

	return spawned_box != null


func _create_delivery_box(data: Variant) -> Node:
	var product_path: String = str(data["product_path"])
	var quantity: int = int(data["quantity"])
	var position: Vector3 = data["position"]

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return null

	var box: RestockBox = (
		RESTOCK_BOX_SCENE.instantiate() as RestockBox
	)

	box.product_data = product
	box.quantity = quantity
	box.position = position
	box.rotation = data["rotation"]

	box.storage_slot_path = NodePath(
		str(data.get("storage_slot_path", ""))
	)

	return box


func _on_node_added(node: Node) -> void:
	if node.name != "MultiplayerSpawner":
		return

	if str(node.get_parent().name) != "Deliveries":
		return

	var spawner: MultiplayerSpawner = node as MultiplayerSpawner

	if spawner == null:
		return

	spawner.spawn_function = _create_delivery_box


func restore_saved_boxes() -> void:
	if not multiplayer.is_server():
		return

	if StoreManager.restock_boxes.is_empty():
		return

	var deliveries: Node3D = _get_deliveries()

	if deliveries == null:
		push_warning("Cannot restore restock boxes: Deliveries not found.")
		return

	var spawner: MultiplayerSpawner = (
		deliveries.get_node_or_null("MultiplayerSpawner")
		as MultiplayerSpawner
	)

	if spawner == null:
		return

	var restored_count: int = 0

	for box_data: Dictionary in StoreManager.restock_boxes:
		var product_path: String = str(box_data["product_path"])
		var quantity: int = int(box_data["quantity"])

		var slot_path: NodePath = NodePath(
			str(box_data.get("storage_slot_path", ""))
		)

		# Restore boxes to their assigned slots first.
		if not slot_path.is_empty():
			var slot: RestockBoxSlot = (
				get_node_or_null(slot_path) as RestockBoxSlot
			)

			if slot != null:
				if spawn_box_in_slot(
					product_path,
					quantity,
					slot
				):
					restored_count += 1
					continue

			push_warning(
				"Unable to restore assigned storage slot: %s"
				% str(slot_path)
			)

		# Ordinary delivery boxes, or boxes whose original
		# storage slots no longer exist.
		var position_data: Array = box_data["position"]
		var rotation_data: Array = box_data["rotation"]

		var global_position: Vector3 = Vector3(
			float(position_data[0]),
			float(position_data[1]),
			float(position_data[2])
		)

		var global_rotation: Vector3 = Vector3(
			float(rotation_data[0]),
			float(rotation_data[1]),
			float(rotation_data[2])
		)

		var global_box_transform: Transform3D = Transform3D(
			Basis.from_euler(global_rotation),
			global_position
		)

		var local_box_transform: Transform3D = (
			deliveries.global_transform.affine_inverse()
			* global_box_transform
		)

		var spawned_box: Node = spawner.spawn({
			"product_path": product_path,
			"quantity": quantity,
			"position": local_box_transform.origin,
			"rotation": local_box_transform.basis.get_euler()
		})

		if spawned_box != null:
			restored_count += 1

	print("RESTOCK BOXES RESTORED: ", restored_count)

# SAVE STATES

func get_save_data() -> Dictionary:
	return {
		"pending_orders": pending_orders.duplicate(true),
		"pending_order_paths": pending_order_paths.duplicate(),
		"placed_orders": placed_orders.duplicate(true),
		"next_order_id": next_order_id,
		"waiting_starter_stock": waiting_starter_stock.duplicate(true)
	}


func load_save_data(data: Dictionary) -> void:
	if not multiplayer.is_server():
		return
		
	waiting_starter_stock = (
		data.get("waiting_starter_stock", {}) as Dictionary
	).duplicate(true)
	
	pending_orders = (
		data.get("pending_orders", {}) as Dictionary
	).duplicate(true)

	pending_order_paths.clear()

	for product_path: Variant in data.get(
		"pending_order_paths",
		[]
	):
		pending_order_paths.append(str(product_path))

	placed_orders.clear()

	for order: Dictionary in data.get("placed_orders", []):
		placed_orders.append(order.duplicate(true))

	next_order_id = maxi(
		1,
		int(data.get("next_order_id", 1))
	)

	# Backward compatibility with older stock orders.
	var legacy_orders: Dictionary = data.get(
		"confirmed_orders",
		{}
	)

	if not legacy_orders.is_empty():
		var previous_day: int = maxi(
			1,
			int(data.get("last_processed_day", 1))
		)

		placed_orders.append({
			"id": next_order_id,
			"products": legacy_orders.duplicate(true),
			"remaining_products": legacy_orders.duplicate(true),
			"total_cost": 0.0,

			"placed_day": previous_day,
			"placed_hour": 20,
			"placed_minute": 0,

			"delivery_day": previous_day + 1,
			"delivery_hour": 10,
			"delivery_minute": 0
		})

		next_order_id += 1

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)


func reset_stock_orders() -> void:
	if not multiplayer.is_server():
		return

	pending_orders.clear()
	pending_order_paths.clear()
	placed_orders.clear()
	waiting_starter_stock.clear()

	next_order_id = 1

	_sync_pending_orders.rpc(
		pending_orders,
		pending_order_paths
	)

	_sync_placed_orders.rpc(placed_orders)


func spawn_unlock_starter_stock(product_path: String) -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	if not ResourceLoader.exists(product_path):
		return

	var product: ProductData = load(product_path) as ProductData

	if product == null:
		return

	waiting_starter_stock[product_path] = (
		int(waiting_starter_stock.get(product_path, 0))
		+ 10
	)

	_process_waiting_starter_stock()


func _process_waiting_starter_stock() -> void:
	if tutorial_mode:
		return

	if not multiplayer.is_server():
		return

	if waiting_starter_stock.is_empty():
		return

	var deliveries: Node3D = _get_deliveries()

	if deliveries == null:
		return

	var cargo_area: DeliveryCargoArea = _get_delivery_cargo_area()

	var spawner: MultiplayerSpawner = (
		deliveries.get_node_or_null("MultiplayerSpawner")
		as MultiplayerSpawner
	)

	if cargo_area == null or spawner == null:
		return

	for product_path: String in waiting_starter_stock.keys():
		var remaining_quantity: int = int(
			waiting_starter_stock[product_path]
		)

		while remaining_quantity > 0:
			var box_quantity: int = mini(
				remaining_quantity,
				10
			)

			if not _spawn_box_in_cargo(
				deliveries,
				cargo_area,
				spawner,
				product_path,
				box_quantity
			):
				return

			remaining_quantity -= box_quantity

			waiting_starter_stock[product_path] = (
				remaining_quantity
			)

			print(
				"STARTER STOCK DELIVERED: ",
				product_path,
				" x",
				box_quantity
			)

		waiting_starter_stock.erase(product_path)


func enter_tutorial_mode() -> void:
	if tutorial_mode:
		return
	
	# Preserve the regular store's orders.
	_saved_pending_orders = pending_orders.duplicate(true)
	_saved_pending_order_paths = pending_order_paths.duplicate()
	_saved_placed_orders = placed_orders.duplicate(true)
	_saved_waiting_starter_stock = waiting_starter_stock.duplicate(true)
	_saved_next_order_id = next_order_id

	tutorial_mode = true
	tutorial_allow_ordering = false
	tutorial_allow_submission = false

	# Start with a clean training environment.
	pending_orders.clear()
	pending_order_paths.clear()
	placed_orders.clear()
	waiting_starter_stock.clear()

	next_order_id = 1
	
	tutorial_cash = 0.0
	
	pending_order_updated.emit(pending_orders)
	placed_orders_updated.emit()

	print("STOCK MANAGER: Entered tutorial mode.")
	
	
func exit_tutorial_mode() -> void:
	if not tutorial_mode:
		return

	# Restore the regular store's orders.
	pending_orders = _saved_pending_orders.duplicate(true)
	pending_order_paths = _saved_pending_order_paths.duplicate()
	placed_orders = _saved_placed_orders.duplicate(true)
	waiting_starter_stock = _saved_waiting_starter_stock.duplicate(true)
	next_order_id = _saved_next_order_id

	_saved_pending_orders.clear()
	_saved_pending_order_paths.clear()
	_saved_placed_orders.clear()
	_saved_waiting_starter_stock.clear()

	tutorial_mode = false
	tutorial_allow_ordering = false
	tutorial_allow_submission = false

	tutorial_cash = 0.0

	pending_order_updated.emit(pending_orders)
	placed_orders_updated.emit()

	print("STOCK MANAGER: Exited tutorial mode.")


func get_available_cash() -> float:
	if tutorial_mode:
		return tutorial_cash

	return StoreManager.store_cash


func set_tutorial_cash(amount: float) -> void:
	if not tutorial_mode:
		return

	tutorial_cash = maxf(amount, 0.0)

	available_cash_updated.emit()


func _spend_order_cash(amount: float) -> bool:
	if not tutorial_mode:
		return StoreManager.spend_cash(amount)

	if amount <= 0.0:
		return false

	if amount > tutorial_cash:
		return false

	tutorial_cash -= amount

	available_cash_updated.emit()

	return true


func deliver_tutorial_order(order_id: int) -> bool:
	if not multiplayer.is_server():
		return false

	if not tutorial_mode:
		return false

	for index: int in range(placed_orders.size()):
		var order: Dictionary = placed_orders[index]

		if int(order["id"]) != order_id:
			continue

		var delivered: bool = _spawn_delivery(order)

		if not delivered:
			_sync_placed_orders.rpc(placed_orders)

			push_warning(
				"Tutorial: Unable to deliver all ordered stock."
			)

			return false

		placed_orders.remove_at(index)

		_sync_placed_orders.rpc(placed_orders)

		print(
			"TUTORIAL: Stock order #",
			order_id,
			" delivered."
		)

		return true

	return false
